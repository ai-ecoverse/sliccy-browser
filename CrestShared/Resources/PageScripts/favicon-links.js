const links = Array.from(document.querySelectorAll('link[rel][href]'));
const icons = links
    .map((link) => {
        const rel = (link.rel || '').toLowerCase().split(/\s+/);
        if (!rel.some((token) => token === 'icon' || token === 'shortcut' || token === 'apple-touch-icon' || token === 'apple-touch-icon-precomposed')) {
            return null;
        }
        return {
            url: link.href,
            rel: link.rel || '',
            sizes: link.sizes?.value || ''
        };
    })
    .filter(Boolean);
const manifests = Array.from(
    document.querySelectorAll('link[rel~="manifest"][href]')
).map((link) => link.href);
return {
    icons,
    manifests: [...new Set(manifests)],
    userAgent: navigator.userAgent || ''
};
