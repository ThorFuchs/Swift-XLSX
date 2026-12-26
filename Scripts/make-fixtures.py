#!/usr/bin/env python3
"""Writes the workbooks in Tests/XLSXTests/Fixtures. All data is invented.

Needs openpyxl, XlsxWriter and LibreOffice (soffice). The results are checked in, so tests need none of them:
    python3 Scripts/make-fixtures.py
"""
import datetime
import pathlib
import subprocess
import tempfile

import openpyxl
import xlsxwriter
from openpyxl.worksheet.table import Table

OUT = pathlib.Path(__file__).resolve().parent.parent / "Tests/XLSXTests/Fixtures"
CREATED = datetime.datetime(2026, 1, 1)


def with_openpyxl(path):
    book = openpyxl.Workbook()
    book.properties.created = book.properties.modified = CREATED
    sheet = book.active
    sheet.title = "Products"
    sheet.append(["id", "name", "price", "since", "active", "total"])
    sheet.append(["0017", "Pen", 1.5, datetime.date(2026, 12, 26), True, "=C2*2"])
    sheet.append(["0018", " Ink & <blue> ", 68.4, datetime.datetime(2026, 1, 2, 14, 30), False, "=C3*2"])
    sheet.append(["0019", "Größe 北京 😀", 12345678901, datetime.time(6, 45), None, "#N/A"])
    sheet["B6"] = "after a gap"
    sheet.merge_cells("A8:C8")
    sheet["A8"] = "merged"
    sheet.add_table(Table(displayName="tbl_products", ref="A1:F4"))
    hidden = book.create_sheet("Hidden")
    hidden.sheet_state = "hidden"
    hidden["A1"] = 17
    hidden["A1"].number_format = "0000"
    book.defined_names["first_price"] = openpyxl.workbook.defined_name.DefinedName(
        "first_price", attr_text="Products!$C$2")
    book.save(path)


def with_xlsxwriter(path):
    book = xlsxwriter.Workbook(str(path), {"date_1904": True})
    book.set_properties({"created": CREATED})
    sheet = book.add_worksheet("Data")
    date = book.add_format({"num_format": "yyyy-mm-dd"})
    hours = book.add_format({"num_format": "[h]:mm"})
    bold = book.add_format({"bold": True})
    sheet.write_row(0, 0, ["id", "value"])
    sheet.write_string(1, 0, "0017")
    sheet.write_number(1, 1, 0.1)
    sheet.write_datetime(2, 0, datetime.datetime(2026, 12, 26), date)
    sheet.write_number(2, 1, 1.5, hours)
    sheet.write_formula(3, 0, "=1+1", None, 2)
    sheet.write_formula(3, 1, '="a"&"b"', None, "ab")
    sheet.write_boolean(4, 0, True)
    sheet.write_blank(4, 1, None, bold)
    sheet.write_rich_string(5, 0, "plain ", bold, "bold", " end")
    sheet.write_string(5, 1, "line\nbreak _x000D_ \x01")
    chart = book.add_chart({"type": "column"})
    chart.add_series({"values": "=Data!$B$2:$B$3"})
    book.add_chartsheet("Chart").set_chart(chart)
    book.close()


def main():
    OUT.mkdir(parents=True, exist_ok=True)
    with_openpyxl(OUT / "openpyxl.xlsx")
    with_xlsxwriter(OUT / "xlsxwriter.xlsx")
    with tempfile.TemporaryDirectory() as folder:
        subprocess.run(
            ["soffice", f"-env:UserInstallation=file://{folder}/profile", "--headless", "--convert-to",
             "xlsx:Calc MS Excel 2007 XML", "--outdir", folder, str(OUT / "openpyxl.xlsx")],
            check=True, stdout=subprocess.DEVNULL)
        (OUT / "libreoffice.xlsx").write_bytes((pathlib.Path(folder) / "openpyxl.xlsx").read_bytes())


main()
