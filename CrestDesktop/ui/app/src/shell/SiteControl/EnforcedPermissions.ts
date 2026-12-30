import { EnforcedSitePermissions, SetSitePermission, type SiteControlTarget } from "@crest/contracts";
import type { CrestCore } from "@crest/core-client";

import type { AcceptedSiteAction } from "./AcceptedSiteAction";

/**
 * Hands the core's answers for the permissions an engine enforces itself to each page's engine, as the Mac's
 * `BrowserPageSitePermissionSession` does. The engine keeps an answer for the whole site, so a site hears one only when
 * it differs from the last: a permission allowed just this once is not taken back by the site's next page.
 */
export class EnforcedPermissions {
    // #region Variables

    /** The answers each Space's sites were last given, by permission name. */
    private readonly applied = new Map<string, Map<string, boolean | null>>();

    // #endregion

    // #region Actions - Applying

    /** Forgets every site but `targets`' own: while a site has no page here, another window may change what it hears. */
    public keepOnly(targets: readonly SiteControlTarget[]): void {
        const open = new Set(targets.map((target) => EnforcedPermissions.siteOf(target)));
        for (const site of this.applied.keys()) if (!open.has(site)) this.applied.delete(site);
    }

    /** Applies the site's answers while `action`'s document is still the one the page shows. */
    public async apply(core: CrestCore, action: AcceptedSiteAction, target: SiteControlTarget): Promise<void> {
        const { origin, pageId, spaceId } = target;
        if (!origin) return;
        const site = EnforcedPermissions.siteOf(target);
        const applied = this.applied.get(site) ?? new Map<string, boolean | null>();
        this.applied.set(site, applied);
        for (const { permission, allowed } of await core.query(EnforcedSitePermissions({ spaceId, origin }))) {
            if (applied.get(permission.name) === allowed) continue;
            if (await action.request(SetSitePermission({ pageId, permission, allowed })))
                applied.set(permission.name, allowed);
        }
    }

    /** What the answers of `target`'s site are kept under. */
    private static siteOf({ spaceId, origin }: SiteControlTarget): string {
        return JSON.stringify([spaceId, origin?.scheme, origin?.host, origin?.port]);
    }

    // #endregion
}
