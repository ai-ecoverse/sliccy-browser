const normalized = (rawValue) => {
  try {
    const url = new URL(rawValue, document.baseURI);
    const labels = url.hostname.toLowerCase().split('.');
    const googleIndex = labels.lastIndexOf('google');
    const googlePrefix = labels.slice(0, googleIndex);
    const googleSuffixCount = labels.length - googleIndex - 1;
    const isGoogleRedirect = googleIndex >= 0
      && (googlePrefix.length === 0
        || googlePrefix.every((label) => label === 'www'))
      && googleSuffixCount >= 1
      && googleSuffixCount <= 2
      && url.pathname === '/url';
    if (isGoogleRedirect) {
      const destination = url.searchParams.get('q') || url.searchParams.get('url');
      if (destination) return normalized(destination);
    }
    if (url.protocol !== 'http:' && url.protocol !== 'https:') return null;
    url.hash = '';
    return url.href;
  } catch (_) {
    return null;
  }
};

const normalizedVisitedURLs = new Set(
  visitedURLs.map(normalized).filter(Boolean)
);
return Array.from(document.querySelectorAll('a[href]'))
  .map((link) => ({
    destination: normalized(link.href),
    source: link.href
  }))
  .filter(({ destination, source }) =>
    destination !== source && normalizedVisitedURLs.has(destination)
  )
  .map(({ source }) => source);
