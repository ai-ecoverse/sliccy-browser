import { untrack } from "svelte";
import { SvelteSet } from "svelte/reactivity";

import {
    AnswerDownloadDestination,
    AnswerWindowPrompt,
    type Intent,
    performPromptMove,
    type PromptMove,
    ShowTab,
    WindowPromptQueue,
} from "@crest/contracts";
import { CoreRejection } from "@crest/core-client";

import { CoreAnswer } from "../../core/CoreAnswer.svelte";
import type { Downloads } from "../../Downloads.svelte";
import { ExtensionStore } from "../../ExtensionStore";
import type { Session } from "../../Session";
import type { SheetQuestion } from "../questions/SheetQuestion";
import type { PromptedQuestions, WindowQuestions } from "../questions/WindowQuestions.svelte";
import { ConsentChoice } from "./ConsentChoice.svelte";
import type { ExtensionInstallReview } from "./ExtensionInstallReview";
import { ExtensionRemoval } from "./ExtensionRemoval.svelte";
import { ExternalApplicationPrompts } from "./ExternalApplicationPrompts.svelte";
import { LoginPrompts } from "./LoginPrompts.svelte";
import { PermissionChoice } from "./PermissionChoice.svelte";
import { PromptAnswering } from "./PromptAnswering";
import type { PromptForm } from "./PromptForm";
import { type DestinationQuestion, PromptPlaces } from "./PromptPlaces";
import { QuitQuestions } from "./QuitQuestions.svelte";
import { SheetFields } from "./SheetFields";
import type { WaitingPermission } from "./WaitingPermission";

/**
 * The prompts waiting on the person in one window, as the core lists them
 * (`WindowPromptQueue`), each where its surface says it shows, as the Mac's
 * `CorePromptHost` and `BrowserDialogPresenter` show them: the questions the
 * window's sheet asks, one at a time in the order asked; each page's
 * permission request in its Site Controls, or over a page that has none
 * (`PagePermission.svelte`); and a download's destination, which the shell's
 * chooser answers. The core says which window and Space
 * each belongs to and lists one only while the window shows it, so a prompt
 * shows only in its own window, goes when its tab or Space is put away and
 * comes back, with empty fields, when it is shown again. An answer goes only
 * inside `AnswerWindowPrompt` for this window, once, and a prompt that has
 * left the queue for any reason takes its surface and its fields with it.
 */
export class WindowPrompts implements PromptedQuestions {
    // #region Static Variables

    /** Each window's prompts, by the session it is open over. */
    private static readonly windows = new WeakMap<Session, WindowPrompts>();

    /** How long to wait before asking again for a destination question another window's chooser still has. */
    private static readonly takenDelay = 500;

    // #endregion

    // #region Variables

    private readonly session: Session;
    private readonly downloads: Downloads;
    private readonly queue: CoreAnswer<WindowPromptQueue>;
    /** Each listed sheet prompt's fields, kept while it is listed so a fresh answer from the core leaves them be. */
    private readonly fields: Map<string, SheetFields>;
    /** Each listed permission request's remember switch. */
    private readonly choices: Map<string, PermissionChoice>;
    /** Each waiting consent's access and copies, as the person left them. */
    private readonly consents: Map<string, ConsentChoice>;
    /** The prompts answered here whose settlement has not arrived, which show nowhere meanwhile. */
    private readonly answering: SvelteSet<string>;
    /**
     * The destination questions handed to the shell's chooser, which is asked
     * once for each until it replies, each with the work that ends then.
     */
    private readonly choosing: Map<string, Promise<void>>;
    private readonly places: PromptPlaces;
    private readonly removal: ExtensionRemoval;
    private readonly externalApplications: ExternalApplicationPrompts;

    /** The questions quitting asks in this window, which the sheet asks before any other. */
    public readonly quitting: QuitQuestions;
    public readonly login: LoginPrompts;

    /** The install review the window shows now, the first in the core's queue, or null. */
    public get review(): ExtensionInstallReview | null {
        return this.places.reviews[0] ?? null;
    }

    /** The quit question, which can interrupt a sheet the person opened. */
    public get prioritySheet(): SheetQuestion | null {
        return this.quitting.sheet;
    }

    /**
     * The question the window's sheet asks now: one quitting asks, an
     * extension's removal the person asked for, or else the oldest listed
     * prompt, either of the last not already answered here.
     */
    public get sheet(): SheetQuestion | null {
        const removal = this.removal.sheet;
        if (removal && !this.answering.has(removal.key)) return removal;
        return (
            this.places.sheets.find((question) => !this.answering.has(question.key)) ?? this.externalApplications.sheet
        );
    }

    /** Whether a Save dialog of this window is open over a download that still waits for it. */
    public get isAskingWhereToSave(): boolean {
        const waiting = this.session.core.state.downloadDestinationPrompts;
        return this.places.destinations.some(
            ({ promptId, surface }) => surface.asksWhereToSave && this.choosing.has(promptId) && waiting.has(promptId),
        );
    }

    // #endregion

    // #region Constructors

    /** The prompts of the window open over `session`, whose sheet questions `questions` asks. */
    public constructor(
        session: Session,
        questions: WindowQuestions,
        downloads: Downloads,
        showsPage: (pageId: string) => boolean,
    ) {
        this.session = session;
        this.downloads = downloads;
        this.fields = new Map();
        this.choices = new Map();
        this.consents = new Map();
        this.answering = new SvelteSet();
        this.choosing = new Map();
        this.queue = new CoreAnswer(session, () => WindowPromptQueue({ windowId: session.shellWindowId }));
        this.places = $derived(
            new PromptPlaces(this, this.queue.current?.waiting ?? [], this.queue.current?.reviews ?? []),
        );
        this.removal = new ExtensionRemoval(session, this);
        this.externalApplications = new ExternalApplicationPrompts(session, showsPage);
        this.quitting = new QuitQuestions(session);
        this.login = new LoginPrompts(session);
        WindowPrompts.windows.set(session, this);
        questions.present(this);
        $effect(() => this.follow(this.places));
    }

    // #endregion

    // #region Actions - Lookup

    /** The prompts of the window `session` is open over, once that window is built. */
    public static of(session: Session): WindowPrompts | undefined {
        return WindowPrompts.windows.get(session);
    }

    /** The permission request waiting on the page `pageId` names, or null. */
    public permissionOn(pageId: string): WaitingPermission | null {
        const waiting = this.places.permissions.get(pageId);
        return waiting && !this.answering.has(waiting.promptId) ? waiting : null;
    }

    /** Whether the prompt was answered here and waits for the core to move it on. */
    public isAnswering(promptId: string): boolean {
        return this.answering.has(promptId);
    }

    /** The fields of the sheet prompt `promptId` names, the same ones for as long as it is listed. */
    public fieldsOf(promptId: string): SheetFields {
        const known = this.fields.get(promptId);
        if (known) return known;
        const fields = new SheetFields();
        this.fields.set(promptId, fields);
        return fields;
    }

    /** The remember switch of the permission request `promptId` names, starting as `remembers`. */
    public choiceOf(promptId: string, remembers: boolean): PermissionChoice {
        return this.choices.get(promptId) ?? new PermissionChoice(remembers);
    }

    /**
     * The access and copies chosen on the review of the install `installId`
     * names: its site access held back as `withholds` says to start, and its
     * copies where the review began with them, as Settings' copy sheet
     * chooses them before the review (`extensions.review`).
     */
    public consentOf(installId: string, promptId: string, withholds: boolean): ConsentChoice {
        const known = this.consents.get(promptId);
        if (known) return known;
        const begun =
            ExtensionStore.shared.review?.installId === installId ? ExtensionStore.shared.review.copySpaceIds : [];
        const consent = new ConsentChoice(withholds, begun);
        this.consents.set(promptId, consent);
        return consent;
    }

    // #endregion

    // #region Actions - Answering

    /**
     * The person pressed a button of the prompt `promptId` names, which
     * makes `move` with what `form` holds. A press on a prompt this window
     * no longer lists, or one already answered, does nothing.
     */
    public answer(promptId: string, move: PromptMove, form: PromptForm): void {
        if (this.answering.has(promptId) || !(this.places.listed.has(promptId) || this.removal.lists(promptId))) {
            form.clear();
            return;
        }
        this.answering.add(promptId);
        performPromptMove(move, new PromptAnswering(this, promptId, form));
        this.removal.answered(promptId);
    }

    /**
     * Sends `intent`, which answers the prompt `promptId` names. A refusal
     * changes nothing and says only which prompt and window, so the prompt
     * shows again while it still waits; nothing else is caught.
     */
    public send(promptId: string, intent: Intent): Promise<void> {
        return this.session.core.send(intent).then(
            () => undefined,
            (error: unknown) => {
                this.answering.delete(promptId);
                if (!(error instanceof CoreRejection)) throw error;
            },
        );
    }

    /**
     * The shell's chooser answered where the file of the download the
     * destination question `promptId` names goes, `path`, or that the person
     * cancelled, null. The core checks that the question still waits in
     * this window, including while the window shows another Space, or was
     * asked in it before its page closed itself.
     */
    public async destinationChosen(promptId: string, path: string | null): Promise<void> {
        if (!this.choosing.delete(promptId) || this.answering.has(promptId)) return;
        this.answering.add(promptId);
        const answer = AnswerDownloadDestination({ promptId, path });
        await this.send(promptId, AnswerWindowPrompt({ windowId: this.session.shellWindowId, answer }));
    }

    /**
     * Waits until no chooser of this window has a question left to answer:
     * each has replied, or its download no longer waits for it.
     */
    public async destinationsChosen(): Promise<void> {
        const { state } = this.session.core;
        let stop = (): void => undefined;
        const settled = new Promise<void>((resolve) => {
            const check = (): void => {
                if (![...this.choosing.keys()].some((promptId) => state.downloadDestinationPrompts.has(promptId)))
                    resolve();
            };
            stop = state.subscribe(check);
            check();
        });
        await Promise.race([Promise.allSettled(this.choosing.values()), settled]);
        stop();
    }

    /**
     * Hands `question` to the shell's chooser. A window that is closing may
     * still have it, so this one asks again until it gets it or the question
     * leaves its queue.
     */
    private async choose(question: DestinationQuestion): Promise<void> {
        const { promptId } = question;
        while (!(await this.downloads.chooseDestination(this, question))) {
            await new Promise((resolve) => setTimeout(resolve, WindowPrompts.takenDelay));
            if (this.places.listed.has(promptId)) continue;
            this.choosing.delete(promptId);
            return;
        }
    }

    // #endregion

    // #region Actions - Following

    /**
     * Follows each answer the core gives: a prompt no longer listed takes
     * its fields, its switch and its answered mark with it, and each new
     * destination question goes to the shell's chooser.
     */
    private follow(places: PromptPlaces): void {
        untrack(() => {
            for (const [promptId, fields] of this.fields) {
                if (places.listed.has(promptId)) continue;
                fields.clear();
                this.fields.delete(promptId);
            }
            const newest = [...places.permissions].find(([, waiting]) => !this.choices.has(waiting.promptId));
            for (const waiting of places.permissions.values()) this.choices.set(waiting.promptId, waiting.choice);
            if (newest) this.focusRequest(newest[0], newest[1].promptId);
            for (const promptId of this.choices.keys()) if (!places.listed.has(promptId)) this.choices.delete(promptId);
            for (const promptId of this.consents.keys())
                if (!places.listed.has(promptId)) this.consents.delete(promptId);
            for (const promptId of this.answering) if (!places.listed.has(promptId)) this.answering.delete(promptId);
            for (const destination of places.destinations) {
                if (this.choosing.has(destination.promptId)) continue;
                this.choosing.set(destination.promptId, this.choose(destination));
            }
        });
    }

    /** Focuses the split card with a newly listed request, as BrowserSiteControlButton does. */
    private focusRequest(pageId: string, promptId: string): void {
        const { core, windowId } = this.session;
        const page = core.state.pages.get(pageId);
        const window = core.state.windows.get(windowId);
        if (
            !core.state.prompts.has(promptId) ||
            !page?.tabId ||
            page.workspaceId !== this.session.workspaceId ||
            !window ||
            window.shownSpaceId !== page.spaceId
        )
            return;
        const cards = window.cards.find((cards) => cards.spaceId === page.spaceId);
        const focused = window.shownTabs.find((shown) => shown.spaceId === page.spaceId)?.tabId;
        if (cards?.splitGroupId && cards.tabIds.includes(page.tabId) && focused !== page.tabId)
            void core.sendQuietly(ShowTab({ windowId, spaceId: page.spaceId, tabId: page.tabId }));
    }

    // #endregion
}
