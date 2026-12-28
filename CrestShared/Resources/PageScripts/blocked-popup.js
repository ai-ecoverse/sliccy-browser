(() => {
  "use strict";
  const nativeOpen = globalThis.open;
  const descriptor = Object.getOwnPropertyDescriptor(globalThis, "open");
  const handler = globalThis.webkit?.messageHandlers?.crestBlockedPopup;
  if (typeof nativeOpen !== "function" || !descriptor || !("value" in descriptor) || !handler) {
    return;
  }

  const documentIdentifier = globalThis.crypto?.randomUUID?.()
    || `${Date.now()}-${Math.random()}`;
  let didReport = false;
  const observedOpen = new Proxy(nativeOpen, {
    apply(target, receiver, argumentsList) {
      const hadUserActivation = globalThis.navigator?.userActivation?.isActive === true;
      const result = Reflect.apply(target, receiver, argumentsList);
      if (result === null && !hadUserActivation && !didReport) {
        didReport = true;
        try {
          handler.postMessage({
            version: 1,
            event: "blocked",
            documentIdentifier,
            userActivated: false
          });
        } catch (_) {}
      }
      return result;
    }
  });

  try {
    Object.defineProperty(globalThis, "open", {
      ...descriptor,
      value: observedOpen
    });
  } catch (_) {}
})();
