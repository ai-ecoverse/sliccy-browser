import React from 'react';

// A silent walkthrough film for the page, played from YouTube's
// privacy-enhanced domain and loaded only when it scrolls near.
export default function HelpVideo({id, title}) {
  return (
    <figure className="help-video">
      <iframe
        src={`https://www.youtube-nocookie.com/embed/${id}?rel=0`}
        title={title}
        loading="lazy"
        allow="encrypted-media; fullscreen; picture-in-picture"
        referrerPolicy="strict-origin-when-cross-origin"
        allowFullScreen
      />
    </figure>
  );
}
