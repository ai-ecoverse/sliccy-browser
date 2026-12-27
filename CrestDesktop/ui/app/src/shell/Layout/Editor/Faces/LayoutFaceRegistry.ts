import type { Component } from "svelte";

import { type LayoutPiece, type LayoutPieceRoleVisitor, visitLayoutPieceRole } from "@crest/contracts";

import AddressFace from "./AddressFace.svelte";
import AppMenuFace from "./AppMenuFace.svelte";
import ButtonsFace from "./ButtonsFace.svelte";
import ExtensionsFace from "./ExtensionsFace.svelte";
import type { LayoutFaceProps } from "./LayoutFaceProps";
import PinsFace from "./PinsFace.svelte";
import RoomFace from "./RoomFace.svelte";
import SpacesFace from "./SpacesFace.svelte";
import TabsFace from "./TabsFace.svelte";
import WidgetsFace from "./WidgetsFace.svelte";

/** Names what pictures each role of a piece in the layout editor, still and without presses of its own. */
export class LayoutFaceRegistry implements LayoutPieceRoleVisitor<Component<LayoutFaceProps>> {
    // #region Variables

    private readonly piece: LayoutPiece;

    // #endregion

    // #region Constructors

    private constructor(piece: LayoutPiece) {
        this.piece = piece;
    }

    // #endregion

    // #region Actions - Drawing

    /** What pictures `piece`. */
    public static of(piece: LayoutPiece): Component<LayoutFaceProps> {
        return visitLayoutPieceRole(piece.kind.role, new LayoutFaceRegistry(piece));
    }

    /** The Mac's window buttons, which no layout holds here. */
    public windowControls(): Component<LayoutFaceProps> {
        return RoomFace;
    }

    public command(): Component<LayoutFaceProps> {
        return this.piece.actions ? ButtonsFace : AppMenuFace;
    }

    public addressField(): Component<LayoutFaceProps> {
        return AddressFace;
    }

    public pinnedTiles(): Component<LayoutFaceProps> {
        return PinsFace;
    }

    public pinnedCells(): Component<LayoutFaceProps> {
        return ExtensionsFace;
    }

    public tabList(): Component<LayoutFaceProps> {
        return TabsFace;
    }

    public spaceSwitcher(): Component<LayoutFaceProps> {
        return SpacesFace;
    }

    public spaceSelector(): Component<LayoutFaceProps> {
        return SpacesFace;
    }

    public widgetDeck(): Component<LayoutFaceProps> {
        return WidgetsFace;
    }

    public emptyRoom(): Component<LayoutFaceProps> {
        return RoomFace;
    }

    // #endregion
}
