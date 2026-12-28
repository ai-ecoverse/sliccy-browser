const image = new Image();
image.src = `data:image/svg+xml;base64,${svgBase64}`;
await image.decode();
const sourceWidth = Math.max(1, image.naturalWidth || maximumPixelSize);
const sourceHeight = Math.max(1, image.naturalHeight || maximumPixelSize);
const scale = maximumPixelSize / Math.max(sourceWidth, sourceHeight);
const width = Math.max(1, Math.round(sourceWidth * scale));
const height = Math.max(1, Math.round(sourceHeight * scale));
const canvas = document.createElement('canvas');
canvas.width = width;
canvas.height = height;
// The picture is read back at once. Without this WebKit draws it on the GPU,
// and a virtual machine that has none can't read it.
const context = canvas.getContext('2d', { willReadFrequently: true });
if (!context) {
    throw new Error('Canvas 2D context is unavailable');
}
context.drawImage(image, 0, 0, width, height);
return canvas.toDataURL('image/png');
