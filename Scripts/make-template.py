#!/usr/bin/env python3
"""Writes the workbook that a person opens and saves again in Excel and Numbers. All data is invented.

    python3 Scripts/make-template.py Template.xlsx
"""
import datetime
import sys

import openpyxl
from openpyxl.cell.rich_text import CellRichText, TextBlock
from openpyxl.cell.text import InlineFont
from openpyxl.styles import Font
from openpyxl.worksheet.table import Table, TableStyleInfo


def main(path):
    book = openpyxl.Workbook()
    book.properties.creator = "Swift-XLSX"
    book.properties.created = book.properties.modified = datetime.datetime(2026, 1, 1)
    sheet = book.active
    sheet.title = "Products"
    sheet.append(["id", "name", "price", "since", "active", "double"])
    rows = [
        ("0017", "Pen", 1.5, datetime.date(2026, 12, 26), True),
        ("0018", "Ink, blue", 68.4, datetime.date(1999, 12, 31), False),
        ("0019", "Größe 北京 😀", 0.1, datetime.date(2024, 2, 29), True),
        ("0020", "Paper", 1234.56, datetime.date(1900, 3, 1), False),
    ]
    for number, row in enumerate(rows, 2):
        sheet.append([*row, f"=C{number}*2"])
        sheet.cell(number, 3).number_format = "#,##0.00"
        sheet.cell(number, 4).number_format = "yyyy-mm-dd"
    table = Table(displayName="tbl_products", ref="A1:F5")
    table.tableStyleInfo = TableStyleInfo(name="TableStyleMedium2", showRowStripes=True)
    sheet.add_table(table)
    sheet["A8"] = "merged"
    sheet.merge_cells("A8:C8")
    sheet["A10"] = "after a gap"

    values = book.create_sheet("Values")
    values.append(["case", "value"])
    cases = [
        ("date and time", datetime.datetime(2026, 1, 2, 14, 30), "yyyy-mm-dd hh:mm"),
        ("time", datetime.time(6, 45), "hh:mm:ss"),
        ("duration", 1.5, "[h]:mm:ss"),
        ("local date format", datetime.date(2026, 12, 26), "mm-dd-yy"),
        ("percent", 0.075, "0.0%"),
        ("currency", 19.9, '#,##0.00 "€"'),
        ("scientific", 0.0000125, "0.00E+00"),
        ("number with leading zeros", 17, "0000"),
        ("15 digits", 123456789012345, "0"),
        ("negative", -42, "General"),
        ("sum of 0.1 and 0.2", "=0.1+0.2", "General"),
        ("text formula", '="a"&"b"', "General"),
        ("empty text formula", '=""', "General"),
        ("boolean formula", "=1=1", "General"),
        ("error formula", "=1/0", "General"),
        ("error value", "=NA()", "General"),
        ("line break", "first\nsecond", "General"),
        ("spaces at both ends", "  text  ", "General"),
        ("markup", "<b>&amp;</b>", "General"),
        ("underscore escape", "_x005F_x0041_", "General"),
        ("formatted text", CellRichText("plain ", TextBlock(InlineFont(b=True), "bold"), " end"), "General"),
        ("no value, only bold", None, "General"),
    ]
    for row, (name, value, code) in enumerate(cases, 2):
        values.cell(row, 1, name)
        cell = values.cell(row, 2, value)
        cell.number_format = code
        if value is None:
            cell.font = Font(bold=True)
    values.row_dimensions[len(cases) + 3].hidden = True
    values.cell(len(cases) + 3, 1, "hidden row")
    values.cell(len(cases) + 3, 2, 1)

    hidden = book.create_sheet("Hidden")
    hidden.sheet_state = "hidden"
    hidden["A1"] = "hidden sheet"
    for page in (sheet, values):
        page.column_dimensions["A"].width = 28
        page.column_dimensions["B"].width = 24
        for column in "CDEF":
            page.column_dimensions[column].width = 13
    book.save(path)


main(sys.argv[1])
