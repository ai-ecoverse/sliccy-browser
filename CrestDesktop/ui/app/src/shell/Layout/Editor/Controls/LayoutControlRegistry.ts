import type { Component } from "svelte";

import { type LayoutPieceControl, type LayoutPieceControlVisitor, visitLayoutPieceControl } from "@crest/contracts";

import ArrangementControl from "./ArrangementControl.svelte";
import ChoiceControl from "./ChoiceControl.svelte";
import FieldButtonsControl from "./FieldButtonsControl.svelte";
import GroupButtonsControl from "./GroupButtonsControl.svelte";
import JoiningControl from "./JoiningControl.svelte";
import type { LayoutControlProps } from "./LayoutControlProps";
import NumberControl from "./NumberControl.svelte";
import SizeControl from "./SizeControl.svelte";
import SwitchControl from "./SwitchControl.svelte";

/** Names what draws each kind of control a piece's settings hold. */
export class LayoutControlRegistry implements LayoutPieceControlVisitor<Component<LayoutControlProps>> {
    // #region Static Variables

    private static readonly shared = new LayoutControlRegistry();

    // #endregion

    // #region Actions - Drawing

    /** What draws `control`. */
    public static of(control: LayoutPieceControl): Component<LayoutControlProps> {
        return visitLayoutPieceControl(control, LayoutControlRegistry.shared);
    }

    public layoutArrangementControl(): Component<LayoutControlProps> {
        return LayoutControlRegistry.drawn(ArrangementControl);
    }

    public layoutChoiceControl(): Component<LayoutControlProps> {
        return LayoutControlRegistry.drawn(ChoiceControl);
    }

    public layoutFieldButtonsControl(): Component<LayoutControlProps> {
        return LayoutControlRegistry.drawn(FieldButtonsControl);
    }

    public layoutGroupButtonsControl(): Component<LayoutControlProps> {
        return LayoutControlRegistry.drawn(GroupButtonsControl);
    }

    public layoutJoiningControl(): Component<LayoutControlProps> {
        return LayoutControlRegistry.drawn(JoiningControl);
    }

    public layoutNumberControl(): Component<LayoutControlProps> {
        return LayoutControlRegistry.drawn(NumberControl);
    }

    public layoutSizeControl(): Component<LayoutControlProps> {
        return LayoutControlRegistry.drawn(SizeControl);
    }

    public layoutSwitchControl(): Component<LayoutControlProps> {
        return LayoutControlRegistry.drawn(SwitchControl);
    }

    /** Forgets which control `component` takes, which the visitor has already matched. */
    private static drawn<Control extends LayoutPieceControl>(
        component: Component<LayoutControlProps<Control>>,
    ): Component<LayoutControlProps> {
        return component as unknown as Component<LayoutControlProps>;
    }

    // #endregion
}
