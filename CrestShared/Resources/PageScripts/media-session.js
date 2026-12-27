(() => {
  "use strict";
  if (globalThis.__crestMediaSessionBridge) return;
  const session = globalThis.navigator?.mediaSession;
  const messageHandler = globalThis.webkit?.messageHandlers?.crestMediaSession;
  if (!session || !messageHandler) return;

  let documentIdentifier = globalThis.crypto?.randomUUID?.()
    || `${Date.now()}-${Math.random()}`;
  const actionHandlers = new Map();
  const knownElements = new Set();
  let sequence = 0;
  let didObservePlayback = false;
  const qualifiedElements = new Map();
  const interacted = new WeakSet();
  const observedElements = new WeakSet();
  const observedRoots = new WeakSet();
  let pageActive = true;
  let scheduled = false;
  let explicitPlaybackQualified = false;
  // What the page names waits a moment for the player it belongs to. A
  // site names its media for a preview too, as YouTube does for a
  // thumbnail the pointer rests on, and then plays that video muted.
  const holdMilliseconds = 2000;
  const sounded = new WeakSet();
  const previews = new WeakSet();
  let holdTimer = null;
  let previewed = null;
  let shown = { title: null, artist: null, album: null };
  let shownArtworkGeneration = 0;
  let shownArtworkDataURL = null;
  /*__CREST_MEDIA_PLAYER_POLICY__*/
  let artworkGeneration = 0;
  let artworkSource = null;
  let artworkDataURL = null;
  let artworkAbortController = null;

  const cleanText = value => {
    if (typeof value !== "string") return null;
    const trimmed = value.trim();
    return trimmed && trimmed.length <= 512 ? trimmed : null;
  };

  const selectedArtworkSource = () => {
    const artwork = session.metadata?.artwork;
    if (!Array.isArray(artwork)) return null;
    let selected = null;
    let selectedArea = -1;
    for (const item of artwork) {
      const source = item?.src;
      if (typeof source === "string" && source.length <=
          __CREST_MAXIMUM_ARTWORK_SOURCE_CHARACTERS__) {
        const match = /^(\d+)x(\d+)$/i.exec(item?.sizes || "");
        const area = match ? Number(match[1]) * Number(match[2]) : 0;
        if (!selected || area > selectedArea) {
          selected = source;
          selectedArea = area;
        }
      }
    }
    return selected;
  };

  const encodedArtworkBlob = (canvas, type, quality) =>
    new Promise(resolve => canvas.toBlob(resolve, type, quality));

  const artworkDataURLFromBlob = blob => new Promise(resolve => {
    const fileReader = new FileReader();
    fileReader.onerror = () => resolve(null);
    fileReader.onload = () => resolve(fileReader.result);
    fileReader.readAsDataURL(blob);
  });

  const boundedOversizeArtwork = async (sourceBlob, generation) => {
    let bitmap;
    try {
      bitmap = await createImageBitmap(sourceBlob);
    } catch (_) {
      return null;
    }
    if (generation !== artworkGeneration) {
      bitmap.close?.();
      return null;
    }
    const scale = Math.min(
      1,
      __CREST_MAXIMUM_OVERSIZE_ARTWORK_PIXEL_SIZE__
        / Math.max(bitmap.width, bitmap.height)
    );
    const canvas = document.createElement("canvas");
    canvas.width = Math.max(1, Math.round(bitmap.width * scale));
    canvas.height = Math.max(1, Math.round(bitmap.height * scale));
    const context = canvas.getContext("2d", { alpha: true });
    if (!context) {
      bitmap.close?.();
      return null;
    }
    context.drawImage(bitmap, 0, 0, canvas.width, canvas.height);
    bitmap.close?.();
    let encoded = await encodedArtworkBlob(
      canvas,
      sourceBlob.type === "image/jpeg" ? "image/jpeg" : "image/png",
      0.92
    );
    if (encoded?.size > __CREST_MAXIMUM_ARTWORK_BYTES__) {
      encoded = await encodedArtworkBlob(canvas, "image/jpeg", 0.86);
    }
    return encoded?.size <= __CREST_MAXIMUM_ARTWORK_BYTES__
      ? encoded : null;
  };

  const readBoundedArtwork = async (response, generation) => {
    const type = response.headers.get("content-type")?.split(";", 1)[0]?.toLowerCase();
    if (!["image/png", "image/jpeg", "image/webp"].includes(type)) return;
    const declaredLength = Number(response.headers.get("content-length"));
    if (Number.isFinite(declaredLength)
        && declaredLength > __CREST_MAXIMUM_ARTWORK_INPUT_BYTES__) return;
    const reader = response.body?.getReader();
    if (!reader) return;
    const chunks = [];
    let total = 0;
    while (true) {
      const part = await reader.read();
      if (part.done) break;
      total += part.value.byteLength;
      if (total > __CREST_MAXIMUM_ARTWORK_INPUT_BYTES__) {
        await reader.cancel();
        return;
      }
      chunks.push(part.value);
    }
    if (generation !== artworkGeneration) return;
    const sourceBlob = new Blob(chunks, { type });
    // Ordinary artwork crosses the bridge byte-for-byte. Rasterize only
    // when the original cannot fit the bounded native payload.
    const retainedBlob = sourceBlob.size
      <= __CREST_MAXIMUM_ARTWORK_BYTES__
      ? sourceBlob
      : await boundedOversizeArtwork(sourceBlob, generation);
    if (!retainedBlob || generation !== artworkGeneration) return;
    const dataURL = await artworkDataURLFromBlob(retainedBlob);
    if (generation !== artworkGeneration
        || typeof dataURL !== "string"
        || dataURL.length >
            __CREST_MAXIMUM_ARTWORK_DATA_URL_CHARACTERS__
        || !/^data:image\/(?:png|jpeg|webp);base64,/i.test(dataURL)) return;
    artworkDataURL = dataURL;
    if (generation === shownArtworkGeneration) shownArtworkDataURL = dataURL;
    post({});
  };

  const refreshArtwork = () => {
    const source = selectedArtworkSource();
    if (source === artworkSource) return;
    artworkSource = source;
    artworkDataURL = null;
    artworkGeneration += 1;
    artworkAbortController?.abort();
    artworkAbortController = null;
    if (!source) return;
    if (/^data:image\/(?:png|jpeg|webp);base64,/i.test(source)
        && source.length <=
            __CREST_MAXIMUM_ARTWORK_DATA_URL_CHARACTERS__) {
      artworkDataURL = source;
      return;
    }
    let url;
    try { url = new URL(source, globalThis.location.href); } catch (_) { return; }
    if (!["http:", "https:", "blob:", "data:"].includes(url.protocol)) return;
    const generation = artworkGeneration;
    artworkAbortController = new AbortController();
    fetch(url, {
      credentials: "same-origin",
      mode: "cors",
      signal: artworkAbortController.signal
    }).then(response => {
      if (!response.ok || generation !== artworkGeneration) return;
      return readBoundedArtwork(response, generation);
    }).catch(() => {});
  };

  const hasTransportHandlers = () => actionHandlers.has("play") && actionHandlers.has("pause");
  const hasExplicitAudioSession = () => hasTransportHandlers() && !!cleanText(session.metadata?.title);
  const mediaSource = element => element.currentSrc || element.src || "";
  const eligiblePlayer = element => {
    if (!element.isConnected || element.ended) return false;
    if (element instanceof HTMLVideoElement) {
      return element.readyState >= 2 && element.videoWidth > 0 && element.videoHeight > 0
        && !isDecorative(element) && hasPlayerControls(element, interacted.has(element));
    }
    return (!isDecorative(element) && hasPlayerControls(element, interacted.has(element)))
      || hasExplicitAudioSession();
  };
  const currentPlayers = () => {
    for (const element of knownElements) {
      if (!element.isConnected) {
        knownElements.delete(element);
        qualifiedElements.delete(element);
        continue;
      }
      if (previews.has(element)) {
        qualifiedElements.delete(element);
        continue;
      }
      const source = mediaSource(element);
      const prior = qualifiedElements.get(element);
      if (prior && (prior.source !== source || prior.stream !== element.srcObject)) {
        qualifiedElements.delete(element);
      }
      if (!eligiblePlayer(element)) {
        qualifiedElements.delete(element);
        continue;
      }
      // Video control eligibility is the same as PiP. Muted intentional
      // video remains valid; audio still needs audible playback to start.
      if (!element.paused && (element instanceof HTMLVideoElement || (!element.muted && element.volume > 0))) {
        qualifiedElements.set(element, { source, stream: element.srcObject });
      }
    }
    return Array.from(qualifiedElements.keys());
  };
  const hasExplicitNonElementPlayback = () => {
    if (didObservePlayback || knownElements.size > 0 || !hasExplicitAudioSession()) {
      explicitPlaybackQualified = false;
      return false;
    }
    if (session.playbackState === "playing") explicitPlaybackQualified = true;
    if (session.playbackState === "none") explicitPlaybackQualified = false;
    return explicitPlaybackQualified;
  };
  const isAudible = players => players.some(element =>
    !element.paused && !element.ended && !element.muted && element.volume > 0);

  const show = () => {
    clearTimeout(holdTimer);
    holdTimer = null;
    previewed = null;
    const metadata = session.metadata;
    shown = {
      title: cleanText(metadata?.title),
      artist: cleanText(metadata?.artist),
      album: cleanText(metadata?.album)
    };
    shownArtworkGeneration = artworkGeneration;
    shownArtworkDataURL = artworkDataURL;
  };
  // No player claimed what the page named within the hold, as when the
  // page names the next song of a stream that plays on, so it shows.
  const hold = () => {
    previewed = null;
    if (holdTimer === null) {
      holdTimer = setTimeout(() => { show(); post({}); }, holdMilliseconds);
    }
  };
  const hasSound = media => !media.muted && media.volume > 0;
  // A player with sound shows what the page named for it. A video that
  // loads or starts without sound, never had any and was never used is a
  // preview: what the page named just before it is the preview's, until
  // the person gives that video sound or the page opens it in place.
  const claim = (media, type) => {
    if (hasSound(media)) {
      sounded.add(media);
      previews.delete(media);
      if (!media.paused && (holdTimer !== null || previewed === media)) show();
    } else if (holdTimer !== null && media instanceof HTMLVideoElement
        && ["loadedmetadata", "play", "playing"].includes(type)
        && !sounded.has(media) && !interacted.has(media)) {
      clearTimeout(holdTimer);
      holdTimer = null;
      previewed = media;
      previews.add(media);
    }
  };

  const post = extra => {
    const players = currentPlayers();
    const explicit = hasExplicitNonElementPlayback();
    const active = pageActive && (players.length > 0 || explicit);
    const playbackState = players.length
      ? (players.some(element => !element.paused) ? "playing" : "paused")
      : (explicit ? session.playbackState : "none");
    const actions = new Set(actionHandlers.keys());
    if (players.length) { actions.add("play"); actions.add("pause"); }
    try {
      messageHandler.postMessage({
        version: 1,
        documentIdentifier,
        sequence: ++sequence,
        location: String(globalThis.location.href).slice(0, 4096),
        invalidated: false,
        active,
        title: shown.title,
        artist: shown.artist,
        album: shown.album,
        artworkDataURL: shownArtworkDataURL,
        playbackState,
        audible: isAudible(players),
        muted: players.length > 0 && players.every(element => element.muted),
        actions: Array.from(actions),
        ...extra
      });
    } catch (_) {}
  };

  const wrapProperty = property => {
    let owner = session;
    let descriptor;
    while (owner && !descriptor) {
      descriptor = Object.getOwnPropertyDescriptor(owner, property);
      owner = Object.getPrototypeOf(owner);
    }
    if (!descriptor?.get || !descriptor?.set) return;
    try {
      Object.defineProperty(session, property, {
        configurable: true,
        enumerable: descriptor.enumerable,
        get() { return descriptor.get.call(session); },
        set(value) {
          descriptor.set.call(session, value);
          queueMicrotask(() => {
            if (property === "metadata") {
              refreshArtwork();
              hold();
            }
            post({});
          });
        }
      });
    } catch (_) {}
  };

  const nativeSetActionHandler = session.setActionHandler;
  if (typeof nativeSetActionHandler === "function") {
    const observedSetActionHandler = new Proxy(nativeSetActionHandler, {
      apply(target, receiver, argumentsList) {
        const [action, handler] = argumentsList;
        const result = Reflect.apply(target, session, argumentsList);
        if (typeof action === "string") {
          if (typeof handler === "function") actionHandlers.set(action, handler);
          else actionHandlers.delete(action);
          queueMicrotask(() => post({}));
        }
        return result;
      }
    });
    try {
      Object.defineProperty(session, "setActionHandler", {
        configurable: true,
        value: observedSetActionHandler
      });
    } catch (_) {}
  }

  wrapProperty("metadata");
  wrapProperty("playbackState");

  const schedule = () => {
    if (scheduled) return;
    scheduled = true;
    setTimeout(() => { scheduled = false; post({}); }, 100);
  };
  const mediaEvents = ["play", "playing", "pause", "ended", "emptied", "volumechange", "loadedmetadata"];
  const observeMedia = event => {
    const media = event.target;
    if (!(media instanceof HTMLMediaElement)) return;
    if (["play", "playing"].includes(event.type)) didObservePlayback = true;
    if (event.type === "emptied" || event.type === "ended") qualifiedElements.delete(media);
    if (event.type === "emptied") {
      sounded.delete(media);
      previews.delete(media);
    }
    claim(media, event.type);
    if (knownElements.size < 32 || knownElements.has(media)) knownElements.add(media);
    post({});
  };
  const attributeObserverOptions = { subtree:true, attributes:true,
    attributeFilter:["controls", "src", "hidden", "inert", "aria-hidden", "role", "class", "style"] };
  const shadowHostTags = new Set([
    "ARTICLE", "ASIDE", "BLOCKQUOTE", "BODY", "DIV", "FOOTER",
    "H1", "H2", "H3", "H4", "H5", "H6", "HEADER", "MAIN", "NAV", "P", "SECTION", "SPAN"
  ]);
  const roots = new Set([document]);
  const pendingRoots = new Set();
  let discoveryTimer = null;
  let observesAttributes = false;
  let mutationObserverPaused = false;
  const updateAttributeObservation = () => {
    let removedRoot = false;
    for (const root of roots) {
      if (root !== document && !root.host?.isConnected) { roots.delete(root); removedRoot = true; }
    }
    const needed = knownElements.size > 0 || qualifiedElements.size > 0;
    if (needed === observesAttributes && !removedRoot) return;
    observesAttributes = needed;
    attributeObserver.disconnect();
    if (!needed) return;
    for (const root of roots) attributeObserver.observe(root, attributeObserverOptions);
  };
  const registerMedia = element => {
    if (!(element instanceof HTMLMediaElement)) return;
    if (knownElements.size < 32) knownElements.add(element);
    if (!observedElements.has(element)) {
      observedElements.add(element);
      for (const type of mediaEvents) element.addEventListener(type, observeMedia);
    }
  };
  const attachShadowRoot = (shadow, scannedRoots) => {
    if (!shadow) return;
    if (!observedRoots.has(shadow)) {
      observedRoots.add(shadow);
      roots.add(shadow);
      if (!mutationObserverPaused) mutationObserver.observe(shadow, { childList:true, subtree:true });
      if (observesAttributes) attributeObserver.observe(shadow, attributeObserverOptions);
    }
    if (!scannedRoots.has(shadow)) discover(shadow, scannedRoots);
  };
  const discover = (root, scannedRoots = new WeakSet()) => {
    if (!root || !root.querySelectorAll) return;
    for (let ancestor = root; ancestor; ancestor = ancestor.parentNode) {
      if (scannedRoots.has(ancestor)) return;
    }
    if (root instanceof HTMLMediaElement) registerMedia(root);
    if (root.shadowRoot) attachShadowRoot(root.shadowRoot, scannedRoots);
    for (const media of root.querySelectorAll('audio, video')) registerMedia(media);
    if (root.firstElementChild || root === document || root instanceof ShadowRoot) {
      const walker = document.createTreeWalker(root, NodeFilter.SHOW_ELEMENT);
      let visited = 0;
      let element = walker.nextNode();
      while (element) {
        if (++visited > 10000) break;
        const tag = element.tagName;
        if (element.shadowRoot && (shadowHostTags.has(tag) || tag.includes('-'))) {
          attachShadowRoot(element.shadowRoot, scannedRoots);
        }
        element = walker.nextNode();
      }
      if (visited <= 10000) scannedRoots.add(root);
    }
  };
  const flushDiscovery = () => {
    if (discoveryTimer !== null) clearTimeout(discoveryTimer);
    discoveryTimer = null;
    if (mutationObserverPaused) {
      mutationObserverPaused = false;
      for (const root of roots) {
        if (root === document || root.host?.isConnected) {
          mutationObserver.observe(root, { childList:true, subtree:true });
        }
      }
    }
    if (!pendingRoots.size) return;
    const hadMedia = knownElements.size > 0 || qualifiedElements.size > 0;
    const scannedRoots = new WeakSet();
    for (const root of pendingRoots) {
      if (root === document || root.isConnected || root.host?.isConnected) discover(root, scannedRoots);
    }
    pendingRoots.clear();
    if (hadMedia || knownElements.size > 0 || qualifiedElements.size > 0) {
      currentPlayers();
      updateAttributeObservation();
      schedule();
    }
  };
  const queueFullRescan = pauseObserver => {
    pendingRoots.clear();
    for (const root of roots) {
      if (root === document || root.host?.isConnected) pendingRoots.add(root);
    }
    if (pauseObserver && !mutationObserverPaused) {
      mutationObserverPaused = true;
      mutationObserver.disconnect();
    }
    if (discoveryTimer === null) discoveryTimer = setTimeout(flushDiscovery, 250);
  };
  const queueDiscovery = node => {
    if (node.nodeType !== Node.ELEMENT_NODE) return;
    if (node instanceof HTMLMediaElement) {
      registerMedia(node);
      updateAttributeObservation();
      schedule();
      return;
    }
    if (!node.firstElementChild && !node.shadowRoot) return;
    if (pendingRoots.has(document)) return;
    if (pendingRoots.size >= 16) {
      queueFullRescan(!knownElements.size && !qualifiedElements.size);
      return;
    }
    pendingRoots.add(node);
    if (discoveryTimer === null) discoveryTimer = setTimeout(flushDiscovery, 250);
  };
  const attributeObserver = new MutationObserver(() => {
    if (knownElements.size || qualifiedElements.size) schedule();
  });
  const mutationObserver = new MutationObserver(records => {
    const hadMedia = knownElements.size > 0 || qualifiedElements.size > 0;
    if (!hadMedia && records.length >= 64) {
      queueFullRescan(true);
      return;
    }
    for (const record of records) {
      for (const node of record.addedNodes) queueDiscovery(node);
    }
    if (hadMedia) schedule();
  });
  mutationObserver.observe(document, { childList:true, subtree:true });
  discover(document);
  updateAttributeObservation();
  for (const type of mediaEvents) document.addEventListener(type, event => {
    observeMedia(event);
    updateAttributeObservation();
  }, { capture:true, passive:true });
  const observeInteraction = event => {
    if (!event.isTrusted || !knownElements.size) return;
    if (event.type === 'keydown' && ![' ', 'Enter', 'k', 'K'].includes(event.key)) return;
    for (const media of knownElements) {
      let container = media;
      for (let depth = 0; container && depth < 4; depth++, container = parentOf(container)) {
        if (container === document.body || container === document.documentElement) break;
        if (event.composedPath().includes(container)) { interacted.add(media); break; }
      }
    }
    schedule();
  };
  document.addEventListener('pointerdown', observeInteraction, true);
  document.addEventListener('keydown', observeInteraction, true);
  // Opening the video a preview showed may name nothing new, so what the
  // page named for the preview waits for its player again.
  const hasMediaActivity = () => knownElements.size > 0 || qualifiedElements.size > 0
    || previewed || didObservePlayback || Boolean(session.metadata) || actionHandlers.size > 0;
  const addressChanged = () => {
    if (previewed) hold();
    if (hasMediaActivity()) schedule();
  };
  for (const name of ['pushState', 'replaceState']) {
    const original = history[name];
    history[name] = function(...args) {
      const result = Reflect.apply(original, this, args);
      addressChanged();
      return result;
    };
  }
  addEventListener('popstate', addressChanged);
  addEventListener('hashchange', addressChanged);
  addEventListener('resize', () => { if (hasMediaActivity()) schedule(); });
  document.addEventListener('visibilitychange', () => { if (hasMediaActivity()) schedule(); });

  const bridge = Object.freeze({
    activate(identifier) {
      if (documentIdentifier !== identifier) {
        documentIdentifier = identifier;
        sequence = 0;
      }
      pageActive = true;
      post({});
    },
    emit() { post({}); },
    perform(action, expectedDocumentIdentifier) {
      if (expectedDocumentIdentifier !== documentIdentifier) return false;
      const players = currentPlayers();
      if (!pageActive || (!players.length && !hasExplicitNonElementPlayback())) return false;
      const handler = actionHandlers.get(action);
      if (typeof handler === "function") handler({ action });
      else if (action === "play" || action === "pause") {
        for (const element of players) {
          if (action === "play") element.play()?.catch(() => {});
          else element.pause();
        }
      } else return false;
      queueMicrotask(() => post({}));
      return true;
    },
    setMuted(muted, expectedDocumentIdentifier) {
      if (expectedDocumentIdentifier !== documentIdentifier) return false;
      const next = muted === true;
      let touched = false;
      if (!pageActive) return false;
      for (const element of currentPlayers()) {
        try {
          element.muted = next;
          touched = true;
        } catch (_) {}
      }
      queueMicrotask(() => post({}));
      return touched;
    }
  });
  Object.defineProperty(globalThis, "__crestMediaSessionBridge", {
    value: bridge,
    configurable: false,
    enumerable: false,
    writable: false
  });
  addEventListener("pagehide", () => {
    pageActive = false;
    artworkGeneration += 1;
    artworkAbortController?.abort();
    post({ invalidated: true, active: false });
  });
  addEventListener("pageshow", () => { pageActive = true; schedule(); });
  queueMicrotask(() => {
    refreshArtwork();
    show();
    post({});
  });
})();
