# Cell Values

What each case of a cell value means, and what the reader leaves to you.

## Missing, blank and empty

| In the file | Result |
|---|---|
| no cell | `nil` from ``XLSXSheet/subscript(_:)`` |
| a cell without a value, usually only with a format | ``XLSXValue/empty`` |
| a text without characters | `.text("")` |

## Numbers

An ``XLSXNumber`` is the decimal text in the file. It never passes through `Double`. ``XLSXNumber/text`` is that text, and
``XLSXNumber/jsonText`` is the same value in the spelling of JSON.

Excel calculates with binary numbers and can store an entered `68.4` as `68.400000000000006`. Use
``XLSXNumber/roundedTo15Digits()`` where you want the number that Excel shows:

```swift
let stored = XLSXNumber("68.400000000000006")
stored?.roundedTo15Digits().text   // "68.4"
```

This is never done for you, because it also changes whole numbers with more than 15 digits.

## Dates and times

In a workbook a date is a number with a date format. The reader looks at the format and reports an ``XLSXDate``. Its text
depends on the date system of the workbook:

```swift
if case .date(let date) = cell.value {
    print(date.iso8601(in: workbook.dateSystem) ?? "no date")   // 2026-12-26
}
```

A date has no time zone. A format that does not say reliably whether the cell is a date is an error, not a guess.

## Formulas

The reader never calculates. An ``XLSXFormula`` has the text of the formula and the result that the last program stored.
The result can be out of date, and some programs store none. Decide for your data whether you accept it:

```swift
func storedValue(_ value: XLSXValue) -> XLSXValue? {
    guard case .formula(let formula) = value else { return value }
    return formula.cachedValue
}
```

## Errors in cells

`#N/A`, `#DIV/0!` and other errors are ``XLSXValue/error(_:)`` with their text. They are content of the workbook and do not
stop the read.
