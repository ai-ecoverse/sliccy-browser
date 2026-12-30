import { BrowserCommand, type LayoutHeldButton } from "@crest/contracts";

// #region Types

/** What the field shows a site's buttons for. */
export interface AddressFieldSite {
    /** Whether the page has Site Controls to open. */
    readonly hasControls: boolean;
    /** Whether Site Controls are open, or have something to ask. */
    readonly needsControls: boolean;
    /** Whether the address can be copied. */
    readonly copies: boolean;
}

// #endregion

/** Which of the buttons an address field holds show now, as the Mac's `SpaceSidebarAddressBand` and its metrics say. */
export class AddressHeldButtons {
    // #region Static Variables

    private static readonly minimumWidth = 200;
    private static readonly touchPointer = "touch";

    /** What a field holds outside a window's layout: Copy Page Link and Site Controls. */
    public static readonly usual: readonly LayoutHeldButton[] = [
        BrowserCommand.copyPageLink,
        BrowserCommand.showSiteControls,
    ].map((command) => ({ id: command.name, command, leads: false, showsOnHover: false, hides: false }));

    // #endregion

    // #region Variables

    private hovering = $state(false);
    private focused = $state(false);
    public width = $state(0);
    /** Whether the pointer or the keyboard is in the field. */
    private readonly isAttended = $derived(this.hovering || this.focused);
    private readonly hasRoom = $derived(this.width >= AddressHeldButtons.minimumWidth);

    // #endregion

    // #region Actions - Reading

    /** Whether the field shows `held` for `site`: a site's own buttons only with one, and one that shows on hover while the field has the pointer. */
    public shows({ command, showsOnHover }: LayoutHeldButton, site: AddressFieldSite): boolean {
        const { button } = command;
        if (!button?.showsWithSite) return !showsOnHover || this.isAttended;
        const { asksForSite } = button.view;
        if (asksForSite ? !site.hasControls : !site.copies) return false;
        if (showsOnHover) return this.isAttended || (asksForSite && site.needsControls);
        return !button.givesWayWhenNarrow || this.hasRoom || this.isAttended;
    }

    // #endregion

    // #region Actions - Input

    public pointerEntered(event: PointerEvent): void {
        this.hovering = event.pointerType !== AddressHeldButtons.touchPointer;
    }

    public pointerLeft(): void {
        this.hovering = false;
    }

    public focusEntered(): void {
        this.focused = true;
    }

    public focusLeft(event: FocusEvent): void {
        this.focused =
            event.currentTarget instanceof Node &&
            event.relatedTarget instanceof Node &&
            event.currentTarget.contains(event.relatedTarget);
    }

    // #endregion
}
