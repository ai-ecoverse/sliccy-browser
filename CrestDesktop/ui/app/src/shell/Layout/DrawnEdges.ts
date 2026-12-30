/**
 * Tells a card how far its drawn sides stand from its laid out ones. The engine
 * draws a box on whole pixels of the screen, while a clip path cuts where it is
 * told, between two pixels too, so a cut that curves into the laid out sides
 * misses the drawn ones.
 */
export class DrawnEdges {
    // #region Static Variables

    /** The property that eases as a bar comes out over the cards. */
    private static readonly cut = "--top-cut";

    /** The engine lays out in this share of a pixel. */
    private static readonly layoutUnit = 1 / 64;

    // #endregion

    // #region Variables

    private readonly element: HTMLElement;

    // #endregion

    // #region Constructors

    private constructor(element: HTMLElement) {
        this.element = element;
    }

    // #endregion

    // #region Actions - Measuring

    /** Keeps the element's edges current as its size changes and as a bar starts to cut it. */
    public static follow(element: HTMLElement): () => void {
        const edges = new DrawnEdges(element);
        const measure = (): void => edges.measure();
        const starts = (event: TransitionEvent): void => {
            if (event.target === element && event.propertyName === DrawnEdges.cut) measure();
        };
        const observer = new ResizeObserver(measure);
        observer.observe(element);
        element.addEventListener("transitionrun", starts);
        return () => {
            observer.disconnect();
            element.removeEventListener("transitionrun", starts);
        };
    }

    /** Measures an element that stands where it is laid out. */
    private measure(): void {
        const { left, right } = this.element.getBoundingClientRect();
        this.element.style.setProperty("--drawn-left", `${DrawnEdges.reach(left)}px`);
        this.element.style.setProperty("--drawn-right", `${-DrawnEdges.reach(right)}px`);
    }

    /** How far to the right of a side, in the interface's pixels, the engine draws it. */
    private static reach(side: number): number {
        const scale = window.devicePixelRatio;
        const laidOut = Math.round((side * scale) / DrawnEdges.layoutUnit) * DrawnEdges.layoutUnit;
        return (Math.round(laidOut) - laidOut) / scale;
    }

    // #endregion
}
