(() => {
  "use strict";
  const handler = globalThis.webkit?.messageHandlers?.crestMediaActivity;
  if (!handler) {
    return;
  }
  let posting = false;
  const post = () => {
    if (posting) {
      return;
    }
    posting = true;
    queueMicrotask(() => {
      posting = false;
      try {
        handler.postMessage(0);
      } catch (_) {}
    });
  };
  for (const type of ["play", "playing", "pause", "ended", "emptied", "abort"]) {
    document.addEventListener(type, post, { capture: true, passive: true });
  }
})();
