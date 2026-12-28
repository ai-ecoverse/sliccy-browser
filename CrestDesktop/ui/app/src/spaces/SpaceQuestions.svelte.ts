import {
    type BeginSpaceLockRemoval,
    type ConfirmDeleteSpace,
    type ConfirmDeleteSpaceWithSubSpaces,
    type ConfirmJoinSpaceGroup,
    type ConfirmSeparateSpace,
    type Intent,
    messageOfRejection,
    type SettingsConfirmedCommit,
    type SpaceDeletionSuccessor,
    type SpaceState,
} from "@crest/contracts";
import { CoreRejection } from "@crest/core-client";

import heraldryCredits from "../../../../../CrestShared/Resources/HeraldicArtworkCredits.txt?raw";
import type { Session } from "../Session";
import type { WindowQuestions } from "../shell/questions/WindowQuestions.svelte";
import { WindowNotices } from "../WindowNotices";
import { SpaceAccess } from "./SpaceAccess";
import { SpaceDeletionQuestion } from "./SpaceDeletionQuestion.svelte";
import { SpaceErasure } from "./SpaceErasure";
import { SpaceGroupQuestion } from "./SpaceGroupQuestion";

// #region Types

/** A Space group change the core asked the window to confirm. */
export interface PendingGroupChange {
    readonly spaceId: string;
    readonly unlockingSpaceIds: readonly string[];
    readonly question: SettingsConfirmedCommit;
    readonly updateNotice: string | null;
    /** What follows the change once it is made, such as the order a card was let go in on the Space manager. */
    readonly then: Intent | null;
}

/** A Space deletion the core asked the window to confirm. */
export interface PendingDeletion {
    readonly spaceId: string;
    readonly unlockingSpaceIds: readonly string[];
    readonly question: SettingsConfirmedCommit;
    readonly successors: readonly SpaceDeletionSuccessor[];
}

// #endregion

/**
 * Presents the Space questions the core asks of this window (`ConfirmSeparateSpace`,
 * `ConfirmJoinSpaceGroup`, `ConfirmDeleteSpace`, `ConfirmDeleteSpaceWithSubSpaces`,
 * `BeginSpaceLockRemoval`, `ShowArtworkCredits`) on the window's question sheet
 * and sends back the concrete intent the core supplied when the person
 * confirms, matching the Mac's `BrowserSpaceGroupConfirmations`.
 */
export class SpaceQuestions {
    // #region Static Variables

    /** How long a confirmed change waits for its question to finish closing, since it redraws much of the window. */
    private static readonly closing = 140;

    /** Device-local key remembering that the first-group update notice has already been shown. */
    private static readonly updateNoticeShown = "crest.subSpaces.updateNoticeShown";

    // #endregion

    // #region Variables

    private readonly session: Session;
    private readonly questions: WindowQuestions;
    private readonly erasure: SpaceErasure;
    private showingCredits = $state(false);

    /** What follows the next change to a Space's group the core asks to confirm, for the Space it names. */
    private following: { readonly spaceId: string; readonly then: Intent } | null = null;

    /** How the credits' backdrop fades in and out, Motion's own fade for opacity, as a question's does. */
    public readonly backdropFade = { duration: 0.3, ease: [0.25, 0.1, 0.35, 1] } as const;

    /** The heraldic artwork's credits, as the Mac's Artwork Credits shows them. */
    public readonly credits = heraldryCredits.trim();

    /** Whether the artwork's credits show. */
    public get showsCredits(): boolean {
        return this.showingCredits;
    }

    // #endregion

    // #region Constructors

    /** The Space questions of the window open over `session`, which asks them on its `questions` sheet. */
    public constructor(session: Session, questions: WindowQuestions) {
        this.session = session;
        this.questions = questions;
        this.erasure = new SpaceErasure(session);
    }

    // #endregion

    // #region Actions - Asking

    /** Presents the core's confirmation for separating a Sub-Space from its group. */
    public confirmSeparation(action: ConfirmSeparateSpace): void {
        this.questions.ask(
            new SpaceGroupQuestion(this, {
                spaceId: action.spaceId,
                unlockingSpaceIds: action.unlockingSpaceIds,
                question: action.question,
                updateNotice: null,
                then: this.takeFollowing(action.spaceId),
            }),
        );
    }

    /** Presents the core's confirmation for making a Space a Sub-Space of another group. */
    public confirmJoin(action: ConfirmJoinSpaceGroup): void {
        this.questions.ask(
            new SpaceGroupQuestion(this, {
                spaceId: action.spaceId,
                unlockingSpaceIds: action.unlockingSpaceIds,
                question: action.question,
                updateNotice: action.updateNotice,
                then: this.takeFollowing(action.spaceId),
            }),
        );
    }

    /** Presents the core's confirmation for deleting one Space. */
    public confirmDeletion(action: ConfirmDeleteSpace): void {
        this.questions.ask(
            new SpaceDeletionQuestion(this, {
                spaceId: action.spaceId,
                unlockingSpaceIds: action.unlockingSpaceIds,
                question: action.question,
                successors: action.successors,
            }),
        );
    }

    /** Presents the core's confirmation for deleting a primary Space together with its Sub-Spaces. */
    public confirmGroupDeletion(action: ConfirmDeleteSpaceWithSubSpaces): void {
        this.questions.ask(
            new SpaceDeletionQuestion(this, {
                spaceId: action.spaceId,
                unlockingSpaceIds: [],
                question: action.question,
                successors: [],
            }),
        );
    }

    /** Authenticates the device owner and sends the core's lock-removal intent. */
    public removeLock(action: BeginSpaceLockRemoval): void {
        void this.unlockAndRemoveLock(action);
    }

    /** Shows the artwork's credits. */
    public showCredits(): void {
        this.showingCredits = true;
    }

    /** Resumes Space deletions a previous launch began. */
    public resumeDeletions(): void {
        void this.erasure.finishAll().catch((error: unknown) => globalThis.reportError(error));
    }

    // #endregion

    // #region Actions - Answers

    public closeCredits(): void {
        this.showingCredits = false;
    }

    /**
     * Sends `then` once the person confirms the next change to the group of
     * `spaceId` the core asks about, as the Mac's `BrowserSpaceGroupChange.followUp`
     * orders the Spaces after a card let go of joins or leaves a group. A
     * change cancelled, or asked about another Space, drops it.
     */
    public follow(spaceId: string, then: Intent): void {
        this.following = { spaceId, then };
    }

    /** The person confirmed `change`, which runs once its question has closed. */
    public changeGroup(change: PendingGroupChange): void {
        setTimeout(() => void this.applyGroupChange(change), SpaceQuestions.closing);
    }

    /** The person confirmed deleting `pending`'s Space with `intent`; it runs once its question has closed. */
    public delete(pending: PendingDeletion, intent: Intent): void {
        setTimeout(() => void this.applyDeletion(pending, intent), SpaceQuestions.closing);
    }

    /** Whether the workspace still holds the Space `spaceId`, which a question about it needs. */
    public holds(spaceId: string): boolean {
        return this.space(spaceId) !== undefined;
    }

    // #endregion

    // #region Actions - Committing

    private async applyGroupChange(change: PendingGroupChange): Promise<void> {
        if (!(await this.unlockAll(change.unlockingSpaceIds))) return;
        try {
            await this.session.core.send(change.question.intent);
            if (change.updateNotice !== null) this.showUpdateNoticeIfDue(change.updateNotice);
            if (change.then !== null) await this.session.core.send(change.then);
        } catch (error: unknown) {
            const reason = error instanceof CoreRejection ? messageOfRejection(error.rejection) : null;
            WindowNotices.shared.postFailure(reason ?? "Crest couldn’t change the Space’s group.");
        }
    }

    private async applyDeletion(pending: PendingDeletion, intent: Intent): Promise<void> {
        if (!(await this.unlockAll(pending.unlockingSpaceIds))) return;
        try {
            await this.erasure.finishAfter(intent, pending.spaceId);
        } catch (error: unknown) {
            const reason =
                error instanceof CoreRejection
                    ? messageOfRejection(error.rejection)
                    : error instanceof Error
                      ? error.message
                      : null;
            WindowNotices.shared.postFailure(reason ?? "Crest couldn’t delete the Space.");
        }
    }

    private async unlockAndRemoveLock(action: BeginSpaceLockRemoval): Promise<void> {
        const space = this.space(action.spaceId);
        if (!space) return;
        if (!(await SpaceAccess.shared.unlockSpace(this.session, space, action.reason, action.relockedMessage))) return;
        try {
            await this.session.core.send(action.intent);
        } catch {
            WindowNotices.shared.postFailure(action.failureMessage);
        }
    }

    private async unlockAll(spaceIds: readonly string[]): Promise<boolean> {
        for (const spaceId of spaceIds) {
            const space = this.space(spaceId);
            if (!space || !(await SpaceAccess.shared.unlockSpace(this.session, space))) return false;
        }
        return true;
    }

    private showUpdateNoticeIfDue(message: string): void {
        try {
            if (localStorage.getItem(SpaceQuestions.updateNoticeShown)) return;
            localStorage.setItem(SpaceQuestions.updateNoticeShown, "1");
        } catch {
            return;
        }
        WindowNotices.shared.post({ message, symbol: "arrow.down.circle" });
    }

    /** What follows a change to the group of `spaceId`, taken once, as its question is asked. */
    private takeFollowing(spaceId: string): Intent | null {
        const following = this.following;
        this.following = null;
        return following?.spaceId === spaceId ? following.then : null;
    }

    private space(spaceId: string): SpaceState | undefined {
        this.session.coreVersion;
        return this.session.core.state.workspaces.get(this.session.workspaceId)?.spaces.get(spaceId);
    }

    // #endregion
}
