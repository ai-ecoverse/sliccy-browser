import { untrack } from "svelte";

import { type DownloadState, WindowChromeLabel } from "@crest/contracts";

import { Timed } from "../animation/Timed";
import type { UtilityPresentation } from "../utilities/UtilityPresentation.svelte";
import { WindowNotices } from "../WindowNotices";
import type { FlightPath } from "./FlyingFileModel.svelte";

// #region Types

/** Reactive inputs supplied to the window's download feedback layer. */
export interface DownloadFlightsSource {
    readonly downloads: readonly DownloadState[];
    readonly profileId: string | null;
    readonly shows: boolean;
    readonly utilities: UtilityPresentation | null;
}

/** One active file flying along an arc. */
export interface DownloadFlight {
    readonly id: string;
    readonly path: FlightPath;
}

// #endregion

/**
 * Watches newly created downloads in the active window and dispatches either a
 * flying-file arc toward the Common Lists button or a "Download started" status
 * notice when the button is hidden or Reduce Motion is enabled.
 */
export class DownloadFlightsModel {
    // #region Static Variables

    /** `BrowserDownloadFeedbackEvent.maximumVisible`: at most this many flights at once. */
    private static readonly maximumVisible = 3;

    /** Slack before window open to accommodate clock skew between core and window. */
    private static readonly startedSlackMs = 2000;

    // #endregion

    // #region Variables

    private readonly source: DownloadFlightsSource;
    private readonly opened: number;
    private seen: ReadonlySet<string> | null;

    /** The files currently flying toward the control. */
    public flights = $state.raw<readonly DownloadFlight[]>([]);

    /** The records we are watching, which a progress report leaves as they are. */
    private readonly downloadIds = $derived.by(() => this.source.downloads.map((download) => download.id).join());

    /** One live-region update for each batch of flights. */
    public announcement = $state(0);

    public readonly startedLabel = WindowChromeLabel.downloadStarted.text;

    // #endregion

    // #region Constructors

    /** Begins watching download arrivals for `source`. */
    public constructor(source: DownloadFlightsSource) {
        this.source = source;
        // Only downloads created after the window opened trigger feedback.
        this.opened = Date.now();
        this.seen = null;

        $effect(() => this.observeDownloads());
        $effect(() => {
            if (Timed.reducesMotion()) untrack(() => (this.flights = []));
        });
    }

    // #endregion

    // #region Actions - Flights

    /** Removes a completed flight once its flying icon lands. */
    public land(id: string): void {
        this.flights = this.flights.filter((flight) => flight.id !== id);
        if (this.pathFor()) this.source.utilities?.recordDownloadArrival();
    }

    private observeDownloads(): void {
        void this.downloadIds;
        untrack(() => {
            const downloads = this.source.downloads;
            const before = this.seen;
            this.seen = new Set(downloads.map((download) => download.id));
            if (!before || !this.source.shows || !document.hasFocus()) return;

            const arrived = downloads.filter(
                (download) =>
                    !before.has(download.id) &&
                    download.profileId === this.source.profileId &&
                    download.createdAt.getTime() >= this.opened - DownloadFlightsModel.startedSlackMs,
            );
            this.showArrivals(arrived);
        });
    }

    private showArrivals(arrived: readonly DownloadState[]): void {
        if (!arrived.length) return;
        const path = this.pathFor();
        if (!path) {
            // One that already finished has said so.
            if (arrived.some((download) => !download.phase.isComplete))
                WindowNotices.shared.post({ message: this.startedLabel, symbol: "arrow.down.circle" });
            return;
        }
        this.announcement++;
        this.flights = [...this.flights, ...arrived.map((download) => ({ id: download.id, path }))].slice(
            -DownloadFlightsModel.maximumVisible,
        );
    }

    /** The Mac targets the actual Common Lists control when the drawer is on screen. */
    private pathFor(): FlightPath | null {
        if (Timed.reducesMotion()) return null;
        const trigger = this.source.utilities?.triggerButton;
        if (!trigger?.isConnected || trigger.closest("[inert]") || !trigger.checkVisibility()) return null;
        const button = trigger.getBoundingClientRect();
        const card = document
            .querySelector<HTMLElement>(".space-content-page.live .page-column.focused")
            ?.getBoundingClientRect();
        if (!card || !button.width || !button.height) return null;
        const x = button.left + button.width / 2;
        const y = button.top + button.height / 2;
        if (x < 0 || x > innerWidth || y < 0 || y > innerHeight) return null;
        if (!trigger.contains(document.elementFromPoint(x, y))) return null;
        return {
            from: { x: card.left + card.width / 2, y: card.top + card.height / 2 },
            to: { x, y },
            top: 0,
        };
    }

    // #endregion
}
