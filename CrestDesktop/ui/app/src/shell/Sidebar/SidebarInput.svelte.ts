import { untrack } from "svelte";

import {
    BrowserCommand,
    CollapseFolder,
    type FolderState,
    type SelectedTabs,
    SelectionMenuAction,
    ShowTab,
} from "@crest/contracts";

import type { Session } from "../../Session";
import { SpacePager } from "../../spaces/SpacePager";
import { SidebarCommand, type SidebarKeyStroke } from "./SidebarCommand";
import { SidebarItem } from "./SidebarItem";
import { type Landing, type LiftItem, SidebarLift } from "./SidebarLift.svelte";
import { SidebarLiftReach } from "./SidebarLiftReach";
import type { SidebarMenus } from "./SidebarMenus";
import { SidebarRowMotion } from "./SidebarRowMotion.svelte";
import { SidebarSelectionMotion } from "./SidebarSelectionMotion";
import type { WindowSidebar } from "./WindowSidebar.svelte";

/** The mounted sidebar's input, as in the Mac's BrowserTabSelectionMonitor. */
export class SidebarInput {
    // #region Static Variables

    private static readonly keys = {
        backspace: 0x08,
        enter: 0x0d,
        escape: 0x1b,
        end: 0x23,
        home: 0x24,
        left: 0x25,
        up: 0x26,
        right: 0x27,
        down: 0x28,
        delete: 0x2e,
        a: 0x41,
        c: 0x43,
        d: 0x44,
    } as const;

    // #endregion

    // #region Variables

    private readonly session: Session;
    private readonly sidebar: WindowSidebar;
    private readonly menus: SidebarMenus;
    private readonly reach: SidebarLiftReach;
    private liftRevision: number | null;

    /** This window's prepared drag and drop. */
    public readonly drag: SidebarLift;

    /** Where the rows stood before a disclosure starts. */
    public readonly motion: SidebarRowMotion;

    /** Pinned tabs a mixed lift left behind, which shake briefly. */
    public shaken: ReadonlySet<string>;

    private get active(): string | null {
        const shown = this.sidebar.shownTabId;
        return shown ? SidebarItem.tab(shown) : null;
    }

    /** What Close closes while the selection has the keyboard and holds more than the shown tab, or null. */
    private get closable(): string[] | null {
        if (!this.hasKeyboard()) return null;
        const selection = this.sidebar.selection;
        const item = this.selectionItemAt(document.activeElement) ?? selection.current.focused;
        const picks = item ? selection.pickedWith(item) : null;
        return picks?.length === 1 && picks[0] === this.active ? null : picks;
    }

    /** Whether the selection stands in front of the tab, so Close closes it first. */
    public get standsInFront(): boolean {
        return this.closable !== null;
    }

    // #endregion

    // #region Constructors

    /**
     * Binds this mounted sidebar's keys and presses to its own window. The
     * Space manager's board (`reach`) lifts its cards' rows with the same
     * drag, and leaves the window's keys and selection to the window's sidebar.
     */
    public constructor(
        session: Session,
        sidebar: WindowSidebar,
        menus: SidebarMenus,
        reach: SidebarLiftReach = SidebarLiftReach.sidebar,
    ) {
        this.session = session;
        this.sidebar = sidebar;
        this.menus = menus;
        this.reach = reach;
        this.liftRevision = null;
        this.shaken = $state.raw<ReadonlySet<string>>(new Set());
        this.drag = new SidebarLift(session, sidebar, this, reach);
        this.motion = new SidebarRowMotion(
            session,
            sidebar,
            this.drag,
            reach.selects ? new SidebarSelectionMotion() : null,
        );
        if (reach.selects) {
            $effect(() => this.listen());
            $effect(() => {
                const lifting = this.drag.current !== null;
                untrack(() => SpacePager.shared.setLocked(lifting));
            });
        }
        $effect(() => {
            if (!this.shaken.size) return;
            const timer = setTimeout(() => {
                this.shaken = new Set();
            }, 360);
            return () => clearTimeout(timer);
        });
    }

    // #endregion

    // #region Actions - Pressing

    /** Begins a drag or takes a modifier press on a selectable row. */
    public press(item: string, event: PointerEvent & { currentTarget: HTMLElement }): void {
        if (event.button !== 0) return;
        if (!this.reach.selects) {
            this.drag.press(SidebarItem.parts(item), event);
            return;
        }
        const selection = this.sidebar.selection;
        if (event.ctrlKey || event.shiftKey) {
            selection.click(item, event.ctrlKey, event.shiftKey, this.active);
            return;
        }
        const expected = selection.revision;
        const settling = selection.isPicking
            ? selection.settled().then(() => {
                  if (!selection.changedSince(expected)) {
                      this.pickAlone(item);
                      this.liftRevision = selection.revision;
                  }
                  return this.liftItem(item);
              })
            : null;
        const lifted = settling ? SidebarItem.parts(item) : this.liftItem(item);
        if (!settling) this.pickAlone(item);
        if (this.drag.press(lifted, event, settling)) this.liftRevision = selection.revision;
    }

    /** Quietly picks a pressed row that the picks do not hold. */
    private pickAlone(item: string): void {
        const { selection } = this.sidebar;
        if (!selection.pickedWith(item)) selection.click(item, false, false, this.active);
    }

    /** The row `item` names as a lift takes it, with the picks it belongs to. */
    private liftItem(item: string): LiftItem {
        const parts = this.sidebar.selection.pickedWith(item)?.map(SidebarItem.parts);
        if (!parts) return SidebarItem.parts(item);
        return {
            ...SidebarItem.parts(item),
            carried: {
                tabIds: parts.filter(({ kind }) => !kind.opensList).map(({ id }) => id),
                folderIds: parts.filter(({ kind }) => kind.opensList).map(({ id }) => id),
            },
        };
    }

    /** Whether the release activates a row, as opposed to selecting or dropping it. */
    public activates(event: MouseEvent | KeyboardEvent): boolean {
        return !event.ctrlKey && !event.shiftKey && this.drag.activates(event);
    }

    /** Shows a tab and quietly selects the corresponding visible unit. */
    public activate(tabId: string): void {
        const { spaceId, selection } = this.sidebar;
        if (!spaceId) return;
        selection.click(SidebarItem.tab(tabId), false, false, this.active);
        void this.session.core.send(ShowTab({ windowId: this.session.windowId, spaceId, tabId }));
    }

    /** Opens or closes the folder, including one drawn inside a retained path. */
    public toggleFolder(folder: FolderState): void {
        const { spaceId, projection, visibility } = this.sidebar;
        if (!spaceId || !projection) return;
        this.motion.prepare();
        const opens = !projection.expanded.has(folder.id);
        if (projection.inherited.has(folder.id)) visibility.setOverride(folder.id, opens);
        if (folder.isCollapsed !== opens) return;
        void this.session.core.send(
            CollapseFolder({
                workspaceId: this.session.workspaceId,
                spaceId,
                folderId: folder.id,
                collapsed: !opens,
            }),
        );
    }

    /** Releases the pins and moves a released anchor or focus to the first remaining tab. */
    public releasePins(pins: readonly string[], remaining: SelectedTabs): void {
        const selection = this.sidebar.selection;
        if (this.liftRevision === null || selection.changedSince(this.liftRevision)) return;
        const member = remaining.members[0];
        selection.letGo(pins.map(SidebarItem.tab), member ? SidebarItem.tab(member.id) : null);
        this.liftRevision = selection.revision;
        this.shaken = new Set(pins);
    }

    /** Carries the picks to the rows the lift placed if the selection stayed current. */
    public landed({ leftSpace, selected, copies }: Landing): void {
        const { selection } = this.sidebar;
        if (this.liftRevision === null || selection.changedSince(this.liftRevision)) return;
        if (leftSpace) {
            selection.clear();
            return;
        }
        selection.selectAll(
            selected.roots.map((row) => [
                row.kind.opensList ? SidebarItem.folder(row.id) : SidebarItem.tab(copies.get(row.id) ?? row.id),
            ]),
        );
    }

    // #endregion

    // #region Actions - Keys

    private listen(): () => void {
        this.sidebar.input = this;
        const keydown = (event: KeyboardEvent): void => {
            if (event.defaultPrevented) return;
            if (
                !this.takeKey({ code: event.keyCode, control: event.ctrlKey, shift: event.shiftKey, alt: event.altKey })
            )
                return;
            event.preventDefault();
            event.stopPropagation();
        };
        const pointer = (event: PointerEvent): void => {
            if (event.target instanceof Element) {
                // Menu choices and their modal questions act on the current picks.
                if (event.target.closest('[role="menu"], [aria-modal="true"]')) return;
                if (this.sidebar.element?.contains(event.target) && this.sidebar.elements.contains(event.target))
                    return;
            }
            const { current, isPicking } = this.sidebar.selection;
            if (current.items.size || current.engaged || isPicking) this.sidebar.selection.clear();
        };
        const focus = (event: FocusEvent): void => {
            if (event.target instanceof HTMLEmbedElement && this.sidebar.selection.isEngaged)
                this.sidebar.selection.clear();
        };
        const command = (event: Event): void => {
            if (!(event instanceof SidebarCommand) || event.defaultPrevented) return;
            if (event.keys !== null && this.takeKey(event.keys)) event.preventDefault();
        };
        window.addEventListener("keydown", keydown, true);
        window.addEventListener("pointerdown", pointer, true);
        window.addEventListener(SidebarCommand.eventName, command);
        document.addEventListener("focusin", focus);
        return () => {
            if (this.sidebar.input === this) this.sidebar.input = null;
            window.removeEventListener("keydown", keydown, true);
            window.removeEventListener("pointerdown", pointer, true);
            window.removeEventListener(SidebarCommand.eventName, command);
            document.removeEventListener("focusin", focus);
        };
    }

    private hasKeyboard(): boolean {
        if (!this.sidebar.selection.isEngaged || this.menus.presenter.showsMenu) return false;
        const active = document.activeElement;
        return active === document.body || this.rowHasFocus(active);
    }

    private rowHasFocus(active: Element | null): boolean {
        return (
            active instanceof HTMLElement &&
            !active.isContentEditable &&
            !active.closest("button, input, select, textarea, [data-roving-action]") &&
            !!this.sidebar.element?.contains(active) &&
            this.sidebar.elements.contains(active)
        );
    }

    private takeKey(key: SidebarKeyStroke): boolean {
        if (key.alt) return false;
        const keys = SidebarInput.keys;
        const selection = this.sidebar.selection;
        if (key.code === keys.escape && this.drag.current) {
            selection.clear();
            return false;
        }
        const active = document.activeElement;
        const onRow = this.rowHasFocus(active);
        if (!this.hasKeyboard() && !onRow) return false;
        if (key.code === keys.escape) {
            selection.clear();
            return true;
        }
        if (key.control && key.code === keys.a) {
            if (key.shift) selection.clear();
            else selection.selectAll();
            return true;
        }
        const { focused } = selection.current;
        const rowItem = onRow ? this.selectionItemAt(active) : undefined;
        const commandItem = rowItem ?? focused;
        if (key.control && !key.shift && commandItem) {
            const action =
                key.code === keys.c
                    ? SelectionMenuAction.copyLinks
                    : key.code === keys.d
                      ? SelectionMenuAction.duplicate
                      : key.code === keys.backspace || key.code === keys.delete
                        ? SelectionMenuAction.delete
                        : null;
            if (action && this.batch(commandItem, action)) return true;
        }
        const moves: readonly number[] = [keys.left, keys.up, keys.right, keys.down, keys.home, keys.end];
        if (moves.includes(key.code) && selection.units.length) {
            // The keyboard is still on the row before until the last step lands, so go on from the focus it leaves.
            const from = selection.isStepping ? null : (rowItem ?? null);
            const backwards = key.code === keys.left || key.code === keys.up || key.code === keys.home;
            const toEdge = key.control || key.code === keys.home || key.code === keys.end;
            void selection.step(from, backwards, toEdge, key.shift, this.active).then((unit) => {
                if (unit) this.sidebar.elements.focus(unit);
            });
            return true;
        }
        if (onRow || key.code !== keys.enter || !focused) return false;
        const { kind, id } = SidebarItem.parts(focused);
        const folder = this.sidebar.space?.folders.find((candidate) => candidate.id === id);
        if (!kind.opensList) this.activate(id);
        if (kind.opensList && folder) this.toggleFolder(folder);
        return true;
    }

    /** The item the focused row represents, when it belongs to the visible selection. */
    private selectionItemAt(row: Element | null): string | undefined {
        const item = this.sidebar.elements.itemAt(row);
        return item !== undefined && this.sidebar.selection.position(item) >= 0 ? item : undefined;
    }

    /** Closes what is selected together, as the selection's own Archive does, while it stands in front. */
    public closeSelection(): void {
        this.act(() => this.closable, SelectionMenuAction.archive);
    }

    private batch(item: string, action: SelectionMenuAction): boolean {
        return this.act(() => this.sidebar.selection.pickedWith(item), action);
    }

    /**
     * Does `action` to the picks `read` answers, or answers that there are
     * none. A step still waiting settles first, so the action takes what the
     * person picked last, unless they picked again or let go meanwhile.
     */
    private act(read: () => string[] | null, action: SelectionMenuAction): boolean {
        const { selection } = this.sidebar;
        const perform = (): boolean => {
            const picks = read();
            if (picks) void this.menus.actOnSelection(picks, action);
            return picks !== null;
        };
        if (!selection.isPicking) return perform();
        const expected = selection.revision;
        void selection.settled().then(() => {
            if (!selection.changedSince(expected)) perform();
        });
        return true;
    }

    // #endregion
}
