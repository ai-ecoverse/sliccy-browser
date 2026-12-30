<script lang="ts">
    /**
     * What a launch shows while its library is still opening, as the Mac's
     * `BrowserLibraryPreparationView` (`LibraryPreparation`). It has no title
     * bar: the browser process answers none of the window's buttons meanwhile.
     */
    let { title }: { title: string } = $props();
</script>

<main class="library-preparation" role="status" data-testid="library-preparation">
    <span class="library-preparation-spinner" aria-hidden="true"></span>
    <span>{title}</span>
</main>

<style>
    .library-preparation {
        height: 100%;
        display: flex;
        flex-direction: column;
        align-items: center;
        justify-content: center;
        gap: var(--crest-space-large);
        background: var(--crest-canvas);
        color: var(--crest-text-display);
        font: var(--crest-type-lead);
    }

    /* Only its transform moves, so it turns while the browser process is busy. */
    .library-preparation-spinner {
        width: 24px;
        height: 24px;
        box-sizing: border-box;
        border: 3px solid color-mix(in srgb, currentColor 20%, transparent);
        border-top-color: currentColor;
        border-radius: 50%;
        animation: library-preparation-spin 0.8s linear infinite;
    }

    @keyframes library-preparation-spin {
        to {
            transform: rotate(360deg);
        }
    }

    @media (forced-colors: active) {
        .library-preparation-spinner {
            border-color: GrayText;
            border-top-color: CanvasText;
        }
    }

    @media (prefers-reduced-motion: reduce) {
        .library-preparation-spinner {
            animation: none;
        }
    }
</style>
