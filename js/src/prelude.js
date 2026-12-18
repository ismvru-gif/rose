// Doit être importé en premier : globals attendus par node-forge & co.
const g = globalThis;
if (typeof g.self === "undefined") g.self = g;
if (typeof g.navigator === "undefined") g.navigator = { userAgent: "Rose", appName: "Netscape" };
// ---------- Polyfills minimalistes fournis par Swift ----------
if (typeof g.setTimeout !== "function") {
  g.setTimeout = (fn, ms, ...args) => g.__native.setTimeout(() => fn(...args), ms || 0);
  g.clearTimeout = () => {};
  g.setInterval = () => 0;
  g.clearInterval = () => {};
}
if (!g.crypto) g.crypto = {};
if (typeof g.crypto.getRandomValues !== "function") {
  g.crypto.getRandomValues = (arr) => {
    const bytes = g.__native.randomBytes(arr.byteLength);
    new Uint8Array(arr.buffer, arr.byteOffset, arr.byteLength).set(bytes);
    return arr;
  };
}

