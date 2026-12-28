import type { AnswerOfQuery, Query, Rejection } from "@crest/contracts";
import { CoreRejection } from "@crest/core-client";

import type { CoreConnection } from "../Session";

/**
 * The core's answer to a question that changes as fast as the pointer moves
 * or the window resizes, where `CoreAnswer` asks every question it is given.
 * One question is out at a time and at most one goes each frame: whatever
 * changes meanwhile waits together, and the next question is built only as it
 * goes, from what is so by then, the last answer included. A slow core so
 * answers fewer questions rather than falling behind, and always the last.
 */
export class FrameAnswer<Q extends Query> {
    // #region Static Variables

    /** How long `final` waits, in milliseconds, before a drop goes by no answer. */
    private static readonly finalWait = 1200;

    // #endregion

    // #region Variables

    private readonly session: CoreConnection;
    private readonly buildQuestion: () => Q | null;
    private latest = $state.raw<AnswerOfQuery<Q> | null>(null);
    private refused = $state.raw<Rejection | null>(null);
    /** Whether what the question is built from changed since one last went. */
    private isDue = false;
    /** Whether a question is out. */
    private isAsking = false;
    /** Whether the core answered the last question, rather than refusing or failing it. */
    private isAnswered = false;
    private frame: number | null = null;
    private sequence = 0;
    /** Who waits for the last answer, and until when. */
    private readonly waits: ((answer: AnswerOfQuery<Q> | null) => void)[] = [];
    private deadline: ReturnType<typeof setTimeout> | null = null;

    /** The latest answer, which may be to a question older than the one that waits, or null before the first. */
    public get current(): AnswerOfQuery<Q> | null {
        return this.latest;
    }

    /** Why the core refused the latest question it was asked, or null when it answered. */
    public get refusal(): Rejection | null {
        return this.refused;
    }

    // #endregion

    // #region Constructors

    /** Asks what `buildQuestion` builds each time a question goes, and nothing while that is null. */
    public constructor(session: CoreConnection, buildQuestion: () => Q | null) {
        this.session = session;
        this.buildQuestion = buildQuestion;
    }

    // #endregion

    // #region Actions - Asking

    /** What the question is built from changed: asks now, or once the question out is answered and a frame has passed. */
    public ask(): void {
        this.isDue = true;
        this.advance();
    }

    /**
     * The answer to the question as it was last asked, for a drop to go by:
     * waits for it if need be. Null when the core refused it, when it took
     * over 1,200 ms, or when `end` came first.
     */
    public final(): Promise<AnswerOfQuery<Q> | null> {
        return new Promise((resolve) => {
            this.waits.push(resolve);
            this.deadline ??= setTimeout(() => this.end(), FrameAnswer.finalWait);
            this.settle();
        });
    }

    /** Forgets every answer and question, so one still out changes nothing when it comes. */
    public end(): void {
        this.sequence += 1;
        this.isDue = false;
        this.isAsking = false;
        this.latest = null;
        this.refused = null;
        this.settle();
    }

    private advance(): void {
        if (!this.isDue || this.isAsking || this.frame !== null) return;
        this.isDue = false;
        const question = this.buildQuestion();
        if (question === null) {
            this.latest = null;
            this.refused = null;
            this.settle();
            return;
        }
        this.isAsking = true;
        this.frame = requestAnimationFrame(() => this.passFrame());
        const sequence = ++this.sequence;
        void this.session.core.query(question).then(
            (answer) => this.accept(sequence, answer),
            (error: unknown) => this.reject(sequence, error),
        );
    }

    private passFrame(): void {
        this.frame = null;
        this.advance();
    }

    private accept(sequence: number, answer: AnswerOfQuery<Q>): void {
        if (sequence !== this.sequence) return;
        this.latest = answer;
        this.refused = null;
        this.isAnswered = true;
        this.proceed();
    }

    private reject(sequence: number, error: unknown): void {
        if (sequence !== this.sequence) return;
        this.refused = error instanceof CoreRejection ? error.rejection : null;
        this.isAnswered = false;
        this.proceed();
        if (!(error instanceof CoreRejection)) throw error;
    }

    private proceed(): void {
        this.isAsking = false;
        this.settle();
        this.advance();
    }

    /** Hands the last answer to whoever waits for it, once no question is out or waiting. */
    private settle(): void {
        if (this.isDue || this.isAsking) return;
        if (this.deadline !== null) clearTimeout(this.deadline);
        this.deadline = null;
        for (const resolve of this.waits.splice(0)) resolve(this.isAnswered ? this.latest : null);
    }

    // #endregion
}
