import { untrack } from "svelte";

import {
    type CommandMatch,
    CommandSection,
    FindShortcutHolders,
    FindShortcuts,
    type FixedShortcut,
    type KeyCap,
    type KeyCombination,
    type MenuChoice,
    type NumberedSelectionTarget,
    type Rejection,
    ResetShortcuts,
    SettingsConfirmedCommit,
    SettingsLabel,
    type ShortcutBinding,
    ShortcutFilter,
    type ShortcutHolders,
    type ShortcutMatches,
    ShortcutRowMenu,
    type ShortcutsChanged,
    TextFormat,
    TextJoinStyle,
} from "@crest/contracts";
import { CoreRejection } from "@crest/core-client";

import { ShortcutKeys } from "../../core/ShortcutKeys";
import type { Session } from "../../Session";
import type { CoreMenuPresenter } from "../../shell/ContextMenu/CoreMenuPresenter";
import type { MenuPoint } from "../../shell/ContextMenu/MenuLayer.svelte";
import type { SettingsCommits } from "../SettingsCommits";
import { CommandShortcutSubject } from "./CommandShortcutSubject";
import { KeyRecorder } from "./KeyRecorder";
import type { ShortcutQuestion } from "./ShortcutQuestion";
import { ShortcutRefusal } from "./ShortcutRefusal";
import { ShortcutRequest } from "./ShortcutRequest";
import { type ShortcutSettingsGroup, ShortcutSettingsRow } from "./ShortcutSettingsRow";
import type { ShortcutSubject } from "./ShortcutSubject";
import { UnusableKeysQuestion } from "./UnusableKeysQuestion";

// #region Types

/** A search by pressing keys: waiting for them, or who holds those pressed. */
interface KeySearch {
    readonly keys: KeyCombination | null;
    readonly holders: ShortcutHolders | null;
}

/** A row waiting for keys, and what they are for: its own subject, or one number of it. */
export interface ShortcutRecording {
    readonly rowId: string;
    readonly subject: ShortcutSubject;
}

// #endregion

/**
 * The shortcut settings, as the Mac's `BrowserShortcutSettingsModel`: what a
 * person looks for, the row that waits for keys, and the row that asks before
 * it takes them from another. The core searches, decides and keeps the
 * choices.
 */
export class ShortcutsModel {
    // #region Variables

    private readonly session: Session;
    private readonly menus: CoreMenuPresenter;
    private readonly commits: SettingsCommits;

    private searched = $state("");
    private chosenFilter = $state.raw(ShortcutFilter.everything);
    private keySearch = $state.raw<KeySearch | null>(null);
    private recordingNow = $state.raw<ShortcutRecording | null>(null);
    private asked = $state.raw<ShortcutQuestion | null>(null);
    private spoken = $state("");

    /**
     * What the search found. It stays until the person looks for something
     * else, so a row whose keys they change does not leave from under them.
     */
    private found = $state.raw<ShortcutMatches | null>(null);
    /** Which search the newest answer is for, and which change of keys. */
    private searches = 0;
    private changes = 0;
    /**
     * Whether Reset All is the last thing the person asked for. The rows it
     * puts back no longer answer the search.
     */
    private awaitsReset = $state(false);
    /** The commands the window offers now, by name, since a search finds only those. */
    private readonly offered = $derived(this.bindings.map((binding) => binding.command.name).join());

    /** Waits for a row's keys, or for the ones to find. */
    public readonly rowKeys = new KeyRecorder({
        receive: (keys) => this.record(keys),
        clear: () => this.clearRecorded(),
        end: () => (this.recordingNow = null),
    });
    public readonly searchKeys = new KeyRecorder({
        receive: (keys) => void this.findHolders(keys),
        end: () => this.endKeySearch(),
    });

    /** The rows the search found, in cards by section, the system's keys last. */
    public readonly groups = $derived.by(() => this.grouped());

    public get search(): string {
        return this.searched;
    }

    public set search(text: string) {
        if (text === this.searched) return;
        this.searched = text;
        this.stopAsking();
    }

    public get filter(): ShortcutFilter {
        return this.chosenFilter;
    }

    public set filter(filter: ShortcutFilter) {
        if (filter === this.chosenFilter) return;
        this.chosenFilter = filter;
        this.keySearch = null;
        this.stopAsking();
    }

    /** Whether the person looks for keys by pressing them. */
    public get findsByKeys(): boolean {
        return this.keySearch !== null;
    }

    /** The keys looked for, or null while the search waits for them. */
    public get keysFound(): readonly KeyCap[] | null {
        return this.keySearch?.holders?.caps ?? null;
    }

    public get recording(): ShortcutRecording | null {
        return this.recordingNow;
    }

    public get question(): ShortcutQuestion | null {
        return this.asked;
    }

    /** What the page says to assistive technology: what a search for keys found, and what a row asks. */
    public get announcement(): string {
        return this.spoken;
    }

    /** Whether any shortcut has other keys than its default ones, for Reset All. */
    public get canResetAll(): boolean {
        return Boolean(this.shortcuts?.isCustomized);
    }

    /** What the page says when the search finds nothing. */
    public get emptyTitle(): string {
        if (this.keySearch) return SettingsLabel.noActionUsesKeys.text;
        if (!this.searched.trim()) return this.chosenFilter.emptyTitle;
        return TextFormat.shared.format(SettingsLabel.noResultsForQuery.text, [this.searched]);
    }

    private get shortcuts(): ShortcutsChanged | null {
        return this.session.state.shortcuts;
    }

    private get bindings(): readonly ShortcutBinding[] {
        return this.shortcuts?.bindings ?? [];
    }

    private get searchQuestion(): FindShortcuts {
        return FindShortcuts({ text: this.keySearch ? "" : this.searched, filter: this.chosenFilter });
    }

    private get matches(): ShortcutMatches {
        const holders = this.keySearch?.holders;
        if (holders) {
            return {
                matches: holders.commands.map((command) => ({ command, foundBy: null })),
                fixed: holders.fixed ? [holders.fixed] : [],
            };
        }
        // The page lists everything until its first answer, which is everything too.
        return (
            this.found ?? {
                matches: this.bindings.map(({ command }) => ({ command, foundBy: null })),
                fixed: this.shortcuts?.fixed.map(({ shortcut }) => shortcut) ?? [],
            }
        );
    }

    // #endregion

    // #region Constructors

    /** The shortcuts of `session`, whose menus open on `menus` and whose Reset All asks through `commits`. */
    public constructor(session: Session, menus: CoreMenuPresenter, commits: SettingsCommits) {
        this.session = session;
        this.menus = menus;
        this.commits = commits;
        $effect(() => {
            const question = this.searchQuestion;
            if (this.offered) untrack(() => void this.find(question));
        });
        $effect(() => {
            if (this.awaitsReset && !this.canResetAll) untrack(() => this.lookAgain());
        });
    }

    // #endregion

    // #region Actions - Searching

    /** Waits for a combination to look for, or goes back to searching by words. */
    public toggleKeySearch(): void {
        this.stopAsking();
        if (this.keySearch) {
            this.keySearch = null;
            return;
        }
        this.filter = ShortcutFilter.everything;
        this.keySearch = { keys: null, holders: null };
    }

    /** Ends the wait for a combination, keeping the one already found. */
    private endKeySearch(): void {
        if (!this.keySearch?.holders) this.keySearch = null;
    }

    private async find(question: FindShortcuts): Promise<void> {
        const search = ++this.searches;
        const found = await this.session.core.query(question);
        if (search === this.searches) this.found = found;
    }

    /** Finds who holds `keys`. */
    private async findHolders(keys: KeyCombination): Promise<void> {
        const search = this.keySearch;
        const holders = await this.session.core.query(FindShortcutHolders({ keys }));
        if (!search || this.keySearch !== search) return;
        this.keySearch = { keys, holders };
        const titles = this.groups.flatMap((group) => group.rows).map((row) => row.title);
        this.announce(holders.caps, titles.length > 0 ? titles : [SettingsLabel.noActionUsesKeys.text]);
    }

    /** Looks up again what the person looks for, so a row that no longer answers to it leaves. */
    private lookAgain(): void {
        this.awaitsReset = false;
        const keys = this.keySearch?.keys;
        if (keys) void this.findHolders(keys);
        else void this.find(this.searchQuestion);
    }

    // #endregion

    // #region Actions - Rows

    private grouped(): readonly ShortcutSettingsGroup[] {
        const { matches, fixed } = this.matches;
        const rows = new Map<CommandSection, ShortcutSettingsRow[]>();
        const shownTargets = new Set<NumberedSelectionTarget>();
        for (const match of matches) {
            const row = this.rowOf(match, shownTargets);
            if (!row) continue;
            const { section } = match.command;
            const card = rows.get(section);
            if (card) card.push(row);
            else rows.set(section, [row]);
        }
        const groups = CommandSection.all.map((section) => ({
            id: section.name,
            title: section.title,
            rows: rows.get(section) ?? [],
        }));
        const { name: id, title } = ShortcutFilter.setBySystem;
        groups.push({ id, title, rows: this.fixedRows(fixed) });
        return groups.filter((group) => group.rows.length > 0);
    }

    /** The row of what `match` found, the first of a target's numbers standing for them all. */
    private rowOf(match: CommandMatch, shownTargets: Set<NumberedSelectionTarget>): ShortcutSettingsRow | null {
        const { command, foundBy } = match;
        const numbers = this.shortcuts?.numbered.find((candidate) => candidate.target === command.selects);
        if (numbers) {
            if (shownTargets.has(numbers.target)) return null;
            shownTargets.add(numbers.target);
            return ShortcutSettingsRow.ofNumbers(numbers, command, foundBy);
        }
        const binding = this.bindings.find((candidate) => candidate.command === command);
        return binding ? ShortcutSettingsRow.ofCommand(binding, foundBy) : null;
    }

    private fixedRows(fixed: readonly FixedShortcut[]): ShortcutSettingsRow[] {
        const bindings = this.shortcuts?.fixed ?? [];
        return bindings.filter(({ shortcut }) => fixed.includes(shortcut)).map(ShortcutSettingsRow.ofFixed);
    }

    /** What the button of `row` waits for, the row's keys or those of the one number the person is changing. */
    public promptOf(row: ShortcutSettingsRow, recording: ShortcutRecording): string {
        const { subject } = recording;
        if (row.subject?.is(subject)) return subject.keysPrompt.text;
        return TextFormat.shared.format(SettingsLabel.keysFor.text, [subject.title]);
    }

    // #endregion

    // #region Actions - Recording

    /** Waits for keys for `row`, or stops waiting for them. */
    public toggleRecording(row: ShortcutSettingsRow): void {
        if (!row.subject) return;
        if (this.recordingNow?.rowId === row.id) this.recordingNow = null;
        else this.beginRecording(row.subject, row.id);
    }

    /** Waits for keys for `subject`, a row's own or one number of it, in the row `rowId`. */
    public beginRecording(subject: ShortcutSubject, rowId: string): void {
        this.endKeySearch();
        this.stopAsking();
        this.recordingNow = { rowId, subject };
    }

    /** Gives what waits the keys that were pressed. */
    private record(keys: KeyCombination): void {
        const recording = this.recordingNow;
        if (!recording) return;
        this.recordingNow = null;
        void this.send(new ShortcutRequest(recording.rowId, recording.subject, keys), false);
    }

    /** Leaves what waits without keys. */
    private clearRecorded(): void {
        const recording = this.recordingNow;
        this.recordingNow = null;
        if (recording) void this.session.core.sendQuietly(recording.subject.clearing);
    }

    // #endregion

    // #region Actions - Changes

    public reset(row: ShortcutSettingsRow): void {
        if (!row.subject) return;
        this.stopAsking();
        void this.send(this.resetOf(row, row.subject), false);
    }

    private resetOf(row: ShortcutSettingsRow, subject: ShortcutSubject): ShortcutRequest {
        return new ShortcutRequest(row.id, subject, null, row.defaultCaps);
    }

    /** Asks before every command goes back to its default keys. */
    public requestResetAll(): void {
        this.stopAsking();
        this.awaitsReset = true;
        this.commits.commit(
            SettingsConfirmedCommit({
                title: SettingsLabel.resetAllShortcutsQuestion.text,
                message: SettingsLabel.resetAllShortcutsMessage.text,
                confirmTitle: SettingsLabel.resetCrestShortcuts.text,
                isDestructive: true,
                intent: ResetShortcuts(),
            }),
        );
    }

    /** Asks the core for `request`, whose row then asks what the core left to the person. */
    public async send(request: ShortcutRequest, takesKeys: boolean): Promise<void> {
        await this.ask(this.refusalOf(request, takesKeys));
    }

    /** Has a row ask the question a change comes back with, unless the person has gone on to something else. */
    private async ask(refusal: Promise<ShortcutQuestion | null>): Promise<void> {
        const change = ++this.changes;
        const question = await refusal;
        if (change !== this.changes) return;
        this.asked = question;
        if (question) this.announce(question.caps, [question.message]);
    }

    private async refusalOf(request: ShortcutRequest, takesKeys: boolean): Promise<ShortcutQuestion | null> {
        const intent = request.intent(takesKeys);
        if (!intent) return UnusableKeysQuestion.invalid(request);
        const { core } = this.session;
        try {
            await core.send(intent);
            return null;
        } catch (error) {
            if (!(error instanceof CoreRejection)) throw error;
            const { keys, defaultCaps } = request;
            const caps = keys ? (await core.query(FindShortcutHolders({ keys }))).caps : defaultCaps;
            return this.questionAbout(error.rejection, request, caps);
        }
    }

    private questionAbout(
        rejection: Rejection | null,
        request: ShortcutRequest,
        caps: readonly KeyCap[],
    ): ShortcutQuestion | null {
        return (rejection && ShortcutRefusal.shared.respond(rejection, { request, caps })) ?? null;
    }

    // #endregion

    // #region Actions - Questions

    public answerQuestion(): void {
        const question = this.asked;
        this.asked = null;
        question?.answer(this);
    }

    public cancelQuestion(): void {
        this.asked = null;
    }

    private stopAsking(): void {
        this.changes += 1;
        this.recordingNow = null;
        this.asked = null;
        this.awaitsReset = false;
    }

    private announce(caps: readonly KeyCap[], parts: readonly string[]): void {
        this.spoken = TextFormat.shared.join(TextJoinStyle.comma, [ShortcutKeys.spokenText(caps), ...parts]);
    }

    // #endregion

    // #region Actions - Menu

    /** Opens the menu of `row` where the pointer pressed. */
    public openMenuAt(row: ShortcutSettingsRow, event: MouseEvent): void {
        event.preventDefault();
        event.stopPropagation();
        this.openMenu(row, event);
    }

    /** Opens the menu of `row` below its `button`. */
    public openMenuBelow(row: ShortcutSettingsRow, button: HTMLElement): void {
        const bounds = button.getBoundingClientRect();
        this.openMenu(row, { clientX: bounds.right, clientY: bounds.bottom, endsAtPoint: true });
    }

    private openMenu(row: ShortcutSettingsRow, point: MenuPoint): void {
        const { subject } = row;
        if (!subject) return;
        const label = TextFormat.shared.format(SettingsLabel.shortcutActionsForCommand.text, [row.title]);
        const { clientX, clientY, endsAtPoint } = point;
        void this.menus.open({ clientX, clientY, endsAtPoint, label }, ShortcutRowMenu({ command: subject.command }), {
            isCurrent: true,
            didChoose: (choice, refusal) => this.didChoose(choice, refusal, this.resetOf(row, subject)),
        });
    }

    /**
     * The page's part in what the person chose in a row's menu: it waits for
     * the keys of the number they picked, and the row asks before `reset`
     * takes keys another command has. Clearing or resetting ends whatever else
     * the page asks; the other choices leave it.
     */
    private didChoose(choice: MenuChoice, refusal: Promise<Rejection | null>, reset: ShortcutRequest): void {
        if ("recorded" in choice) {
            this.beginRecording(new CommandShortcutSubject(choice.recorded), reset.rowId);
            return;
        }
        if (!("action" in choice)) return;
        this.stopAsking();
        void this.ask(refusal.then((refused) => this.questionAbout(refused, reset, reset.defaultCaps)));
    }

    // #endregion
}
