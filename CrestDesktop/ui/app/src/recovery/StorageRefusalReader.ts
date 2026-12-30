import { RejectionResponder, type StorageNeedsSpace } from "@crest/contracts";

import { StorageRefusal } from "./StorageRefusal";

/** Recognizes the core's refusals to open its session, answering nothing for any other rejection. */
export class StorageRefusalReader extends RejectionResponder<void, StorageRefusal> {
    // #region Actions - Recognizing

    public override storageUnreadable(): StorageRefusal {
        return StorageRefusal.unreadable;
    }

    public override storageRestoreInterrupted(): StorageRefusal {
        return StorageRefusal.unreadable;
    }

    public override storageFromNewerApp(): StorageRefusal {
        return StorageRefusal.newerApp;
    }

    public override storageNeedsSpace(refused: StorageNeedsSpace): StorageRefusal {
        return new StorageRefusal(false, refused.bytes);
    }

    // #endregion
}
