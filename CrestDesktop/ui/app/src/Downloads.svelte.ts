import { type DownloadState, WindowChromeLabel } from "@crest/contracts";
import type { ShellDownloadPicture, ShellFileDrop, ShellFileLift, ShellPictureSize } from "@crest/core-client";

import { DownloadedFile } from "./DownloadedFile";
import { DownloadFolderPath } from "./DownloadFolderPath";
import type { Session } from "./Session";
import type { DestinationQuestion } from "./shell/prompts/PromptPlaces";
import type { WindowPrompts } from "./shell/prompts/WindowPrompts.svelte";
import { SpaceAccess } from "./spaces/SpaceAccess";
import { WindowNotices } from "./WindowNotices";

/**
 * What a person does with downloads and how destination prompts are answered,
 * matching the Mac's `BrowserDownloadCenter` and `BrowserDownloadPrompts`: a
 * finished file goes where the core asks the window to take it (`OpenDownloadFile`,
 * `RevealDownloadInFolder`) through the shell, and a destination question
 * the window's prompts hand it goes to the shell's chooser.
 */
export class Downloads {
    // #region Variables

    private readonly session: Session;

    // #endregion

    // #region Constructors

    public constructor(session: Session) {
        this.session = session;
    }

    // #endregion

    // #region Actions - Queries

    /** A profile's downloads, newest first. */
    public of(profileId: string): readonly DownloadState[] {
        return this.session.core.state.downloads.filter((download) => download.profileId === profileId);
    }

    /**
     * A picture of the finished file of the download `downloadId`, fitting
     * `size`, as the shell's system draws it (`ShellTransport.downloadPicture`).
     * None without a shell, as in the browser's development host, where the
     * row shows the file's kind.
     */
    public picture(
        downloadId: string,
        size: ShellPictureSize,
        signal?: AbortSignal,
    ): Promise<ShellDownloadPicture | null> {
        return this.session.shell?.downloadPicture(downloadId, size, signal) ?? Promise.resolve(null);
    }

    /**
     * Carries the finished file of the download `downloadId` out with the
     * pointer, its picture lifted from where `lift` says it lies, and answers
     * how it was put down (`ShellTransport.dragDownloadFile`). None without a
     * shell, or from a shell that carries no file, where the picture travels
     * only within the window and comes back.
     */
    public dragFile(downloadId: string, lift: ShellFileLift): Promise<ShellFileDrop | null> {
        return this.session.shell?.dragDownloadFile(downloadId, lift) ?? Promise.resolve(null);
    }

    /**
     * Which of the downloads `downloadIds` still have their finished file
     * where it was saved (`ShellTransport.downloadFilesPresent`). Every one
     * does without a shell, or where the shell cannot tell, as in the
     * browser's development host.
     */
    public async presentFiles(downloadIds: readonly string[], signal?: AbortSignal): Promise<ReadonlySet<string>> {
        const present = await (this.session.shell?.downloadFilesPresent(downloadIds, signal) ?? Promise.resolve(null));
        return present ?? new Set(downloadIds);
    }

    // #endregion

    // #region Actions - Intents

    /**
     * Says the download `downloadId` finished, by its name, with Open when
     * `offersOpen`. A Space locked since the notice showed keeps its file.
     * The notice is keyed by the download's profile, for the window to put
     * away once it may no longer name that profile's files.
     */
    public announceFinished(downloadId: string, offersOpen: boolean): void {
        const download = this.session.core.state.downloads.find((candidate) => candidate.id === downloadId);
        if (!download) return;
        WindowNotices.shared.post({
            key: download.profileId,
            message: WindowChromeLabel.downloadFinished.text.replace("{0}", () => download.filename),
            symbol: "checkmark.circle.fill",
            action: offersOpen
                ? {
                      title: WindowChromeLabel.openFinishedDownload.text,
                      perform: () => {
                          if (!this.isLocked(download.profileId)) this.openFile(downloadId);
                      },
                  }
                : undefined,
        });
    }

    /** Whether any Space browsing with the profile `profileId` is locked, which keeps its files from being named or opened. */
    public isLocked(profileId: string): boolean {
        void this.session.coreVersion;
        const { core } = this.session;
        return [...core.state.workspaces.values()]
            .filter((workspace) => !workspace.kind.isPrivate)
            .flatMap((workspace) => [...workspace.spaces.values()])
            .some((space) => space.profileId === profileId && SpaceAccess.shared.isLocked(core, space));
    }

    /** Opens the finished file of the download `downloadId`. */
    public openFile(downloadId: string): void {
        this.file(downloadId)?.open();
    }

    /** Shows the finished file of the download `downloadId` in Explorer. */
    public revealFile(downloadId: string): void {
        this.file(downloadId)?.reveal();
    }

    /** Shares a finished download, as the Mac shares the saved file. */
    public shareFile(downloadId: string): void {
        const download = this.session.core.state.downloads.find((candidate) => candidate.id === downloadId);
        if (download) this.file(downloadId)?.share(download.filename);
    }

    /** The saved file of the download `downloadId`, once it has one and the shell is here to take it. */
    private file(downloadId: string): DownloadedFile | null {
        const shell = this.session.shell;
        const path = this.session.core.state.downloads.find((candidate) => candidate.id === downloadId)?.destination;
        return shell && path ? new DownloadedFile(shell, path) : null;
    }

    // #endregion

    // #region Actions - Destination prompts

    /**
     * Asks the shell where the file `question` asks about goes, as the Mac's
     * `BrowserDownloadPrompts` asks the save panel or resolves the Space's
     * folder (`DownloadPrompts.swift:55-68`): the shell claims the question
     * for this window, then shows its Save dialog in the Space's folder when
     * the question asks where to save, or names a free file in that folder,
     * the Downloads folder unless the Space chose another. Its reply
     * goes back to the window's `prompts` for the core to check, even if the
     * window has changed Spaces. Answers whether the question was this
     * window's to ask: false while another window's chooser has it. Without a
     * shell the question keeps waiting.
     */
    public async chooseDestination(prompts: WindowPrompts, question: DestinationQuestion): Promise<boolean> {
        const shell = this.session.shell;
        if (!shell) return true;
        const { promptId, spaceId, surface } = question;
        const folder = this.folderFor(spaceId)?.path ?? null;
        const answer = await shell.downloadDestination(
            promptId,
            surface.suggestedFilename,
            surface.asksWhereToSave,
            folder,
        );
        if ("taken" in answer) return false;
        await prompts.destinationChosen(promptId, answer.path);
        return true;
    }

    /**
     * The folder the Space `spaceId` names chose, as the Mac's
     * `BrowserPlatformDownloadDirectory` resolves it, or null for the
     * Downloads folder.
     */
    private folderFor(spaceId: string): DownloadFolderPath | null {
        const preferences = this.session.core.state.downloadPreferences.find(
            (candidate) => candidate.spaceId === spaceId,
        );
        return DownloadFolderPath.of(preferences?.folder);
    }

    // #endregion
}
