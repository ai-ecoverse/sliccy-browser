import type { LibraryChip, LibraryField, UtilityFilter } from "@crest/contracts";

/**
 * One row a field's page of the filter flyout offers, as the Mac's
 * BrowserLibraryFilterEditor draws it: one of the field's choices, a website
 * the Space knows, or the text typed, which Return also applies. Each carries
 * the filter it adds.
 */
export class LibraryFilterOption {
    // #region Variables

    /** The filter the row adds. */
    public readonly chip: LibraryChip;
    public readonly title: string;
    public readonly symbol: string;
    /** Whether the row is a filter already applied, which its checkmark says. */
    public readonly applied: boolean;
    /** Whether the row is the text typed, which Return adds and whose symbol is tinted. */
    public readonly typed: boolean;

    // #endregion

    // #region Constructors

    private constructor(chip: LibraryChip, title: string, symbol: string, applied: boolean, typed: boolean) {
        this.chip = chip;
        this.title = title;
        this.symbol = symbol;
        this.applied = applied;
        this.typed = typed;
    }

    // #endregion

    // #region Actions - Making

    /** A choice the field offers, applied while a chip of the same choice and sense is. */
    public static choice(
        field: LibraryField,
        choice: UtilityFilter,
        excluded: boolean,
        chips: readonly LibraryChip[],
    ): LibraryFilterOption {
        const chip = LibraryFilterOption.chip(field, choice, "", excluded);
        return new LibraryFilterOption(chip, choice.title, choice.symbol, LibraryFilterOption.has(chips, chip), false);
    }

    /** A website the Space knows, applied while a chip for it in the same sense is. */
    public static host(
        field: LibraryField,
        host: string,
        excluded: boolean,
        chips: readonly LibraryChip[],
    ): LibraryFilterOption {
        const chip = LibraryFilterOption.chip(field, null, host, excluded);
        return new LibraryFilterOption(chip, host, "globe", LibraryFilterOption.has(chips, chip), false);
    }

    /** The text typed, named as its chip will read. */
    public static typed(field: LibraryField, text: string, excluded: boolean, title: string): LibraryFilterOption {
        return new LibraryFilterOption(
            LibraryFilterOption.chip(field, null, text, excluded),
            title,
            field.symbol,
            false,
            true,
        );
    }

    // #endregion

    // #region Actions - Reading

    private static chip(
        field: LibraryField,
        choice: UtilityFilter | null,
        value: string,
        excluded: boolean,
    ): LibraryChip {
        return { field, choice, value, excluded, start: null, until: null };
    }

    private static has(chips: readonly LibraryChip[], chip: LibraryChip): boolean {
        return chips.some(
            (other) =>
                other.field === chip.field &&
                other.choice === chip.choice &&
                other.value === chip.value &&
                other.excluded === chip.excluded,
        );
    }

    // #endregion
}
