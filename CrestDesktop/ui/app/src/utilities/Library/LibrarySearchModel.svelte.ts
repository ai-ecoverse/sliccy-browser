import { untrack } from "svelte";

import { type SpaceState, TextFormat, UtilityLabel, UtilitySurface } from "@crest/contracts";
import { entranceScale, motion } from "@crest/design";

import { PoseAnimation } from "../../animation/PoseAnimation";
import { KeyboardKey } from "../../core/KeyboardKey";
import type { UtilityPresentation } from "../UtilityPresentation.svelte";

// #region Types

interface LibrarySearchSource {
    /** The Space whose Library the search searches, which it names and leads with the crest of. */
    readonly space: SpaceState;
}

// #endregion

/**
 * The search of a Space's Library, as the Mac's `BrowserUtilitySearchToolbar`
 * draws it for a Space: the address field it takes the place of, led by the
 * Space's crest, which grows in as it does.
 */
export class LibrarySearchModel {
    // #region Variables

    private readonly presentation: UtilityPresentation;
    private readonly source: LibrarySearchSource;
    /** The view the search opened with, which it keeps naming while it goes. */
    private readonly opened: UtilitySurface;

    /** The Library's view the search searches. */
    public get surface(): UtilitySurface {
        return this.presentation.surface ?? this.opened;
    }

    public get space(): SpaceState {
        return this.source.space;
    }

    /** What the empty field says, naming the Space, as "Search Work Library". */
    public get prompt(): string {
        return TextFormat.shared.format(this.surface.spaceSearchPromptFormat, [this.source.space.settings.name]);
    }

    public get searchText(): string {
        return this.presentation.searchText;
    }

    public get hasSearchText(): boolean {
        return this.presentation.hasSearchText;
    }

    public get clearLabel(): string {
        return UtilityLabel.clearSearch.text;
    }

    // #endregion

    // #region Constructors

    public constructor(presentation: UtilityPresentation, source: LibrarySearchSource) {
        this.presentation = presentation;
        this.source = source;
        this.opened = untrack(() => presentation.surface) ?? UtilitySurface.library;
    }

    // #endregion

    // #region Actions - Search

    public search(text: string): void {
        this.presentation.search(text);
    }

    public clear(): void {
        this.presentation.clearSearch();
    }

    /** Escape clears a search, and with nothing to clear closes the Library. */
    public handleKeydown(event: KeyboardEvent): void {
        if (!KeyboardKey.escape.matches(event) || event.isComposing) return;
        event.preventDefault();
        event.stopPropagation();
        if (this.presentation.hasSearchText) this.presentation.clearSearch();
        else this.presentation.dismiss();
    }

    // #endregion

    // #region Actions - Motion

    /** Grows the crest in from the entrance scale as the search takes the address field's place. */
    public growCrest(node: HTMLElement): () => void {
        const growth = PoseAnimation.play(node, { scale: entranceScale }, { scale: 1 }, motion.spaceSwipe);
        return () => growth.cancel();
    }

    // #endregion
}
