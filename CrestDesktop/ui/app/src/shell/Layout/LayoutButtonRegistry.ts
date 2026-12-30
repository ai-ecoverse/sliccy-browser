import type { Component } from "svelte";

import { type BrowserCommand, type CommandButtonViewVisitor, visitCommandButtonView } from "@crest/contracts";

import type { LayoutButtonProps } from "./LayoutButtonProps";
import CommandPieceButton from "./Pieces/CommandPieceButton.svelte";
import HistoryPieceButton from "./Pieces/HistoryPieceButton.svelte";
import LibraryPieceButton from "./Pieces/LibraryPieceButton.svelte";
import ReloadPieceButton from "./Pieces/ReloadPieceButton.svelte";
import SiteControlsPieceButton from "./Pieces/SiteControlsPieceButton.svelte";

/** Names the component that draws the button of each command a layout holds. */
export class LayoutButtonRegistry implements CommandButtonViewVisitor<Component<LayoutButtonProps>> {
    // #region Static Variables

    private static readonly shared = new LayoutButtonRegistry();

    // #endregion

    // #region Actions - Drawing

    /** What draws the button of `command`, or null for a command no layout has a button for. */
    public static of(command: BrowserCommand): Component<LayoutButtonProps> | null {
        return command.button && visitCommandButtonView(command.button.view, LayoutButtonRegistry.shared);
    }

    public plain(): Component<LayoutButtonProps> {
        return CommandPieceButton;
    }

    public historyStep(): Component<LayoutButtonProps> {
        return HistoryPieceButton;
    }

    public reload(): Component<LayoutButtonProps> {
        return ReloadPieceButton;
    }

    public siteControls(): Component<LayoutButtonProps> {
        return SiteControlsPieceButton;
    }

    public library(): Component<LayoutButtonProps> {
        return LibraryPieceButton;
    }

    public downloads(): Component<LayoutButtonProps> {
        return CommandPieceButton;
    }

    public extensions(): Component<LayoutButtonProps> {
        return CommandPieceButton;
    }

    // #endregion
}
