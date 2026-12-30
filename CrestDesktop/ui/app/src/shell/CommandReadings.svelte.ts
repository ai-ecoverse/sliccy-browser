import {
    type BrowserCommand,
    type CommandContext,
    type CommandReading,
    CommandReadings as CommandReadingsQuestion,
} from "@crest/contracts";

import { CoreAnswer } from "../core/CoreAnswer.svelte";
import type { CoreConnection } from "../Session";

/**
 * What each command would do now in one window, as the Mac's
 * `CommandReadingsModel` holds them: the core reads them all in one answer,
 * asked again when what the window says of itself or a change the question
 * names moves one. The last answer stays drawn until the next arrives.
 */
export class CommandReadings {
    // #region Variables

    private readonly answer: CoreAnswer<CommandReadingsQuestion>;
    private readonly byCommand = $derived.by(
        () => new Map(this.answer.current?.map((reading) => [reading.call.command, reading])),
    );

    // #endregion

    // #region Constructors

    /** Reads the commands where `context` says, which is asked again as what it read changes. */
    public constructor(session: CoreConnection, context: () => CommandContext) {
        this.answer = new CoreAnswer(session, () => CommandReadingsQuestion({ context: context(), only: null }));
    }

    // #endregion

    // #region Actions - Reading

    /** What `command` would do now, or null before the first answer and where this device does not offer it. */
    public of(command: BrowserCommand): CommandReading | null {
        return this.byCommand.get(command) ?? null;
    }

    // #endregion
}
