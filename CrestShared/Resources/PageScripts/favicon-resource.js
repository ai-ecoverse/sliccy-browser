if (location.href !== pageURL) return null;
const target = new URL(resourceURL);
// Cross-origin public resources use the credential-free native loader.
if (target.origin !== location.origin || target.username || target.password) return null;
const controller = new AbortController();
const timeout = setTimeout(() => controller.abort(), 12000);
try {
    const response = await fetch(target.href, {
        credentials: 'same-origin',
        referrer: '',
        referrerPolicy: 'no-referrer',
        cache: 'no-store',
        headers: { Accept: accept },
        signal: controller.signal
    });
    if (!response.ok || !response.body) return null;
    const length = Number(response.headers.get('content-length'));
    if (length > maximumByteCount) return null;
    const reader = response.body.getReader();
    const chunks = [];
    let count = 0;
    while (true) {
        const { done, value } = await reader.read();
        if (done) break;
        count += value.byteLength;
        if (count > maximumByteCount) return null;
        chunks.push(value);
    }
    if (!count) return null;
    let binary = '';
    for (const chunk of chunks) {
        for (let offset = 0; offset < chunk.length; offset += 8192) {
            binary += String.fromCharCode(...chunk.subarray(offset, offset + 8192));
        }
    }
    return {
        base64: btoa(binary),
        mimeType: (response.headers.get('content-type') || '').split(';')[0].trim().toLowerCase(),
        url: response.url
    };
} catch {
    return null;
} finally {
    controller.abort();
    clearTimeout(timeout);
}
