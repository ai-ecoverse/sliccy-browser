import { tick, untrack } from "svelte";
import type { Attachment } from "svelte/attachments";

import { MenuLabel, SettingsDestination, SettingsLabel, type SpaceState, UpdateLabel } from "@crest/contracts";

import type { Session, SessionCatalogs } from "../Session";
import type { CoreMenuPresenter } from "../shell/ContextMenu/CoreMenuPresenter";
import type { WindowCommands } from "../shell/WindowCommands";
import { SettingsScrollPosition } from "./controls/SettingsScrollPosition";
import { SettingsLayoutRow } from "./OverWindow/SettingsLayoutRow";
import type { SettingsOverWindowRow } from "./OverWindow/SettingsOverWindowRow";
import { SettingsSpacesRow } from "./OverWindow/SettingsSpacesRow";
import { SettingsEngineCredit } from "./SettingsEngineCredit.svelte";
import { SettingsGlyphTint } from "./SettingsGlyphTint";
import { SettingsNavigation } from "./SettingsNavigation.svelte";
import { SettingsPageModel, type SettingsPageQuestion } from "./SettingsPageModel.svelte";
import { SettingsSearch } from "./SettingsSearch";
import { SettingsTabMemory, type SettingsTabState } from "./SettingsTabMemory";

// #region Types

/** The Settings tab, its window, and the Spaces the window keeps. */
export interface SettingsViewSource {
    readonly session: Session;
    readonly menus: CoreMenuPresenter;
    readonly commands: WindowCommands;
    readonly tabId: string;
    readonly spaces: readonly SpaceState[];
    readonly shownSpace: SpaceState;
    readonly acceptsPasswordActions: boolean;
}

// #endregion

/**
 * The Mac's BrowserSettingsView: the current page and the sidebar's search in
 * one Settings tab, with the rows between the catalog's groups that open
 * something over the window: the Space manager, where the Spaces are arranged
 * and each one's settings open, and the layout editor.
 */
export class SettingsViewModel {
    // #region Variables

    /** The state supplied by the window that draws this Settings tab. */
    public readonly source: SettingsViewSource;

    /** This window's remembered Settings tabs. */
    private readonly memory: SettingsTabMemory;

    /** The place and scroll positions remembered for the tab. */
    private readonly kept: SettingsTabState;

    /** The Settings catalog held since the window opened. */
    private readonly destinations: SessionCatalogs["settings"];

    /** The Settings tab's prepared navigation. */
    public readonly navigation: SettingsNavigation;

    /** The engine build credited below the app build. */
    public readonly credit: SettingsEngineCredit;

    /** The text in the sidebar search field. */
    public search = $state("");

    /** The current sidebar filter. */
    private readonly query = $derived(new SettingsSearch(this.search));

    /** The catalog pages shown above the Spaces. */
    public readonly leading = $derived.by(() =>
        this.destinations.leading(this.query).filter((destination) => this.offers(destination)),
    );

    /** The catalog pages shown below the Spaces. */
    public readonly trailing = $derived.by(() => this.destinations.trailing(this.query));

    /** The rows that open something over the window rather than a page, each while the search finds its name. */
    public readonly overWindow = $derived.by(() =>
        this.overWindowRows.filter((row) => this.query.isEmpty || row.isFoundBy(this.query)),
    );

    /** A top-level Settings page or subpage currently shown. */
    public readonly destination = $derived.by(() => {
        const selection = this.navigation.selection;
        return "destination" in selection ? selection.destination : null;
    });

    /** The development session draws the redacted Autofill surface supplied by its native host. */
    public readonly showsPasswords = $derived.by(
        () =>
            this.destination === SettingsDestination.passwords &&
            this.source.session.shell?.supportsPasswordManagement === true,
    );

    /** The Space whose own Settings page is selected, if it is still present. */
    public readonly selectedSpace = $derived.by(() => {
        const selection = this.navigation.selection;
        return "spaceId" in selection ? this.source.spaces.find((space) => space.id === selection.spaceId) : undefined;
    });

    /** The remembered scroll on the selected catalog page. */
    public readonly pageScroll: ReturnType<typeof SettingsScrollPosition.binding> | undefined = $derived.by(() =>
        this.destination ? SettingsScrollPosition.binding(this.kept.scrolls, this.destination.name) : undefined,
    );

    /** The query for the catalog page currently shown. */
    public readonly question: SettingsPageQuestion | null = $derived.by(() =>
        this.destination && this.destination !== SettingsDestination.passwords
            ? SettingsPageModel.destinationQuestion(this.source.session, this.destination)
            : null,
    );

    /** Labels shared with the core's Settings surfaces. */
    public readonly labels = SettingsLabel;

    /** The accessible title of the sidebar. */
    public readonly settingsTitle = MenuLabel.settings.text;

    /** Every row that opens something over the window, in the Mac's order. */
    private readonly overWindowRows: readonly SettingsOverWindowRow[];

    /** The app's build version as printed below its name. */
    public get version(): string {
        return UpdateLabel.version.text.replace("%@", () => this.source.session.buildVersion);
    }

    /** Position and identity for each Space page's scroll. */
    public get scrolls(): Map<string, number> {
        return this.kept.scrolls;
    }

    /** The Space tabs the core offers. */
    public get tabs(): SessionCatalogs["settings"]["spaceTabs"] {
        return this.destinations.spaceTabs;
    }

    // #endregion

    // #region Constructors

    /** Creates navigation over the current tab's remembered place and follows tab lifetime. */
    public constructor(source: SettingsViewSource) {
        this.source = source;
        this.memory = SettingsTabMemory.shared;
        this.kept = this.memory.place(source.tabId);
        this.destinations = source.session.presentedCatalogs.settings;
        this.overWindowRows = [new SettingsSpacesRow(source.session), new SettingsLayoutRow(source.commands)];
        this.navigation = new SettingsNavigation(source.session, source.tabId, this.kept);
        this.credit = new SettingsEngineCredit(navigator);
        $effect(() => this.memory.markResident(this.source.tabId));
        $effect(() => this.memory.forgetClosed(this.source.spaces));
        $effect(() => this.leaveMissingSpace());
    }

    // #endregion

    // #region Actions - Sidebar navigation

    /** Autofill also needs the native vault in this window. */
    private offers(destination: SettingsDestination): boolean {
        return (
            destination !== SettingsDestination.passwords ||
            this.source.session.shell?.supportsPasswordManagement === true
        );
    }

    /** Whether the sidebar row represents the current catalog page or its parent. */
    public selectsPage(destination: SettingsDestination): boolean {
        return this.destination === destination || this.destination?.parent === destination;
    }

    /** Scrolls the sidebar to a page's row as it is picked, or as a search that hid it ends. */
    public revealing(destination: SettingsDestination): Attachment<HTMLElement> {
        return (row) => {
            const list = this.selectsPage(destination) ? row.closest(".settings-nav") : null;
            if (list) SettingsViewModel.reveal(row, list);
        };
    }

    /**
     * Shows the sidebar's first results at each letter of a search, as the Mac's list does, and the picked page's
     * row again as the search ends. It waits for the rows the search brings back, which reveal themselves.
     */
    public followingSearch(): Attachment<HTMLElement> {
        return (list) => {
            const isSearching = !this.query.isEmpty;
            void tick().then(() => {
                const picked = isSearching ? null : list.querySelector("[aria-current]");
                if (isSearching) list.scrollTop = 0;
                if (picked) SettingsViewModel.reveal(picked, list);
            });
        };
    }

    /**
     * Scrolls `list` as far as it takes to show `row`. Only the list scrolls: scrollIntoView would also pull a Space
     * that is still sliding in out of its place.
     */
    private static reveal(row: Element, list: Element): void {
        const shown = list.getBoundingClientRect();
        const place = row.getBoundingClientRect();
        list.scrollTop += Math.min(0, place.top - shown.top) + Math.max(0, place.bottom - shown.bottom);
    }

    /** The colour of a page's sidebar symbol in the window's appearance. */
    public tint(destination: SettingsDestination): string {
        return SettingsGlyphTint.of(destination.color, this.source.session.appearance.readsDark);
    }

    /** Returns the sidebar search to the full catalog. */
    public clearSearch(): void {
        this.search = "";
    }

    /** The accessible title for a subpage's back button. */
    public backLabel(parent: SettingsDestination): string {
        return SettingsLabel.backToPage.text.replace("%@", () => parent.title);
    }

    /** Opens a Space on the tab last used in this Settings tab. */
    public showSpace(spaceId: string): void {
        this.navigation.showSpace(spaceId, this.navigation.spaceTab);
    }

    /** Returns to General when the selected Space closes. */
    private leaveMissingSpace(): void {
        if ("spaceId" in this.navigation.selection && !this.selectedSpace)
            untrack(() => this.navigation.showPage(SettingsDestination.general));
    }

    // #endregion
}
