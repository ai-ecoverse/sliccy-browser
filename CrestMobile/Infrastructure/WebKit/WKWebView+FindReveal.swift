import WebKit

extension WKWebView {
    // MARK: - Static Variables

    /// Scrolls the page to the match a search selected, and whatever scrolls
    /// around it inside the page, unless the match stands clear of the page's
    /// edges already, where the find bar and the page's own bars lie.
    private static let revealMatch = """
        // The match in `page`, also in shadow trees the page left open. One in a
        // form field, or in a tree the page keeps to itself, is what holds it.
        const matchIn = (page) => {
            const selection = page.getSelection(), roots = [];
            if (!selection?.rangeCount) return null;
            if (!selection.isCollapsed) return selection.getRangeAt(0);
            for (;;) {
                const found = selection.getComposedRanges({ shadowRoots: roots })[0];
                const root = found?.startContainer.childNodes[found.startOffset]?.shadowRoot;
                if (!root || roots.includes(root)) {
                    if (!found || found.collapsed) return null;
                    const range = page.createRange();
                    range.setStart(found.startContainer, found.startOffset);
                    range.setEnd(found.endContainer, found.endOffset);
                    return range;
                }
                roots.push(root);
            }
        };

        // The match may lie in a frame, and that in another. A frame of another
        // site's keeps its match to itself, so the frame stands for it.
        const frames = [];
        let page = document, match = matchIn(page);
        while (!match && page.activeElement?.tagName === "IFRAME") {
            frames.push(page.activeElement);
            page = page.activeElement.contentDocument;
            if (!page) break;
            match = matchIn(page);
        }
        let target = match?.startContainer, measure = () => match.getBoundingClientRect();
        if (!match) {
            if (page || !frames.length) return;
            const frame = target = frames.pop();
            measure = () => frame.getBoundingClientRect();
        }

        // How far to scroll a room for what reaches from `start` to `end` to
        // stand in its middle, or for the start of what is longer than the room.
        const travel = (start, end, from, size, edge) => {
            const isSeen = start - from >= edge && end - from <= size - edge;
            const fills = start <= from + edge && end >= from + size - edge;
            if (isSeen || fills) return 0;
            return end - start > size - 2 * edge ? start - from - edge : (start + end - size) / 2 - from;
        };
        const way = (room, edge) => {
            const seen = measure();
            return {
                left: travel(seen.left, seen.right, room.left, room.width, 0),
                top: travel(seen.top, seen.bottom, room.top, room.height, edge),
            };
        };

        // Outward from the match: the boxes that scroll, then the page they are
        // in, then the same around the frame that page is in.
        const isStill = matchMedia("(prefers-reduced-motion: reduce)").matches;
        for (;;) {
            const { scrollingElement, body, defaultView: view } = target.ownerDocument;
            let position = "";
            for (let box = target; box; box = box.parentNode ?? box.host) {
                if (box.nodeType !== Node.ELEMENT_NODE || box === body || box === scrollingElement) continue;
                const style = view.getComputedStyle(box);
                if (["fixed", "sticky"].includes(style.position)) position = style.position;
                const scrolls = box.scrollHeight > box.clientHeight || box.scrollWidth > box.clientWidth;
                if (!scrolls || box === target || !/auto|scroll/.test(style.overflow)) continue;
                box.scrollBy({ ...way(box.getBoundingClientRect(), 0), behavior: "instant" });
            }
            const frame = frames.pop();
            // What stays put as the page scrolls is not brought closer by it.
            if (position !== "fixed") {
                const { offsetLeft: left, offsetTop: top, width, height } = view.visualViewport;
                const { left: x, top: y } = way({ left, top, width, height }, frame || position ? 0 : 72);
                if (x || y) view.scrollBy({ left: x, top: y, behavior: frame || isStill ? "instant" : "smooth" });
            }
            if (!frame) return;
            const inner = measure;
            measure = () => {
                const seen = inner(), around = frame.getBoundingClientRect();
                const left = around.left + frame.clientLeft + seen.left;
                return new DOMRect(left, around.top + frame.clientTop + seen.top, seen.width, seen.height);
            };
            target = frame;
        }
        """

    /// Leaves a caret where the match a search selected begins, in the page and
    /// in the frames down to the one that holds it.
    private static let returnToMatch = """
        for (let page = document; page; page = page.activeElement?.contentDocument) {
            const selection = page.getSelection();
            if (selection?.rangeCount) selection.collapseToStart();
        }
        """

    // MARK: - Actions - Find

    /// Has the next search start at the match the last one selected. WebKit
    /// starts after it, which takes a query to another match with each letter.
    func returnToFoundMatch() {
        callAsyncJavaScript(Self.returnToMatch, in: nil, in: .defaultClient)
    }

    /// Brings the match a search just selected into view. On touch devices
    /// WebKit selects and marks a match but leaves the page where it is.
    func revealFoundMatch() {
        callAsyncJavaScript(Self.revealMatch, in: nil, in: .defaultClient)
    }
}
