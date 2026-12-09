"""Builds EZFeedRules/CoFID/afcd-foods.json: foods CoFID lacks, from the Australian Food Composition Database.

Owner's choice C (9 Dec 2026): Thai green curry paste, shrimp paste and soured cream, with FSANZ's lab figures.
The file keeps FSANZ's licence (based on CC BY-SA 3.0 Australia): its link, the Limitation of Data Statement, the
"Australian data" statement, the credit and the list of changes travel inside it.

Download "AFCD Release 3 - Nutrient profiles.xlsx" from
https://www.foodstandards.gov.au/science-data/food-nutrient-databases/afcd/data-files, then run:
  python3 tools/make-afcd-foods.py "<path>/AFCD Release 3 - Nutrient profiles.xlsx" \\
      EZFeedCore/Sources/EZFeedRules/CoFID/cofid-2021.json EZFeedCore/Sources/EZFeedRules/CoFID/afcd-foods.json
Python's standard library only.
"""
import hashlib, json, re, sys, zipfile
import xml.etree.ElementTree as ET

src, cofid, out = sys.argv[1], sys.argv[2], sys.argv[3]
fields = json.load(open(cofid))["fields"]
# FSANZ's Public Food Key, our name (UK words, ending "(Australia)"), CoFID's food group.
foods = [
    ("F006469", "Paste, green curry, commercial (Australia)", "WC"),
    ("F006476", "Paste, shrimp (Australia)", "WC"),
    # UK soured cream is about 18% fat; FSANZ's regular sour cream is about 35%.
    ("F003267", "Cream, soured, about 18% fat (Australia)", "BJC"),
]
# Our field -> FSANZ's column heading (spaces squeezed). Energy is kJ (with dietary fibre), converted below.
columns = {
    "proteinG": "Protein (g)", "fatG": "Fat, total (g)", "saturatesG": "Total saturated fatty acids, equated (g)",
    "carbohydrateG": "Available carbohydrate, without sugar alcohols (g)", "sugarsG": "Total sugars (g)",
    "fibreAOACG": "Total dietary fibre (g)", "sodiumMg": "Sodium (Na) (mg)", "potassiumMg": "Potassium (K) (mg)",
    "calciumMg": "Calcium (Ca) (mg)", "magnesiumMg": "Magnesium (Mg) (mg)", "phosphorusMg": "Phosphorus (P) (mg)",
    "ironMg": "Iron (Fe) (mg)", "copperMg": "Copper (Cu) (mg)", "zincMg": "Zinc (Zn) (mg)",
    "seleniumUg": "Selenium (Se) (ug)", "iodineUg": "Iodine (I) (ug)",
    "retinolUg": "Retinol (preformed vitamin A) (ug)", "vitaminAUg": "Vitamin A retinol equivalents (ug)",
    "vitaminDUg": "Vitamin D3 equivalents (ug)", "vitaminEMg": "Vitamin E (mg)", "thiaminMg": "Thiamin (B1) (mg)",
    "riboflavinMg": "Riboflavin (B2) (mg)", "niacinMg": "Niacin (B3) (mg)", "vitaminB6Mg": "Pyridoxine (B6) (mg)",
    "vitaminB12Ug": "Cobalamin (B12) (ug)", "folateUg": "Total folates (ug)", "vitaminCMg": "Vitamin C (mg)",
}
energy = "Energy with dietary fibre, equated (kJ)"
# Omega-3 as in extra-foods.json: 18:3 + 18:4 + EPA + DPA + DHA, in grams.
omega3 = [("C18:3w3 (g)", 1), ("C18:4w3 (mg)", 1000), ("C20:5w3 (mg)", 1000), ("C22:5w3 (mg)", 1000),
          ("C22:6w3 (mg)", 1000)]

NS = {"m": "http://schemas.openxmlformats.org/spreadsheetml/2006/main"}


def read_rows(path):
    """Yields each sheet's rows as lists of cell text (empty cells are "")."""
    book = zipfile.ZipFile(path)
    shared = []
    if "xl/sharedStrings.xml" in book.namelist():
        for item in ET.fromstring(book.read("xl/sharedStrings.xml")).findall("m:si", NS):
            shared.append("".join(t.text or "" for t in item.iter(f"{{{NS['m']}}}t")))
    sheets = sorted(n for n in book.namelist() if re.fullmatch(r"xl/worksheets/sheet\d+\.xml", n))
    for name in sheets:
        rows = []
        for row in ET.fromstring(book.read(name)).iter(f"{{{NS['m']}}}row"):
            cells = {}
            for cell in row.findall("m:c", NS):
                letters = re.match(r"[A-Z]+", cell.get("r")).group(0)
                index = 0
                for letter in letters:
                    index = index * 26 + ord(letter) - 64
                kind, value = cell.get("t"), cell.find("m:v", NS)
                if kind == "s" and value is not None:
                    text = shared[int(value.text)]
                elif kind == "inlineStr":
                    text = "".join(t.text or "" for t in cell.iter(f"{{{NS['m']}}}t"))
                else:
                    text = value.text if value is not None and value.text is not None else ""
                cells[index - 1] = text
            rows.append([cells.get(i, "") for i in range(max(cells) + 1)] if cells else [])
        yield rows


def squeeze(text):
    return re.sub(r"\s+", " ", text).strip()


table = None
for rows in read_rows(src):
    for at, row in enumerate(rows[:5]):
        if "Public Food Key" in row:
            heads = [squeeze(h) for h in row]
            table = (heads, rows[at + 1:])
            break
    if table:
        break
heads, body = table
where = {h: i for i, h in enumerate(heads)}
by_key = {row[where["Public Food Key"]]: row for row in body if row}


def value(row, head):
    text = row[where[head]].strip() if where[head] < len(row) else ""
    return float(text) if text else None  # an empty cell is not measured: unknown, never zero


rows = []
for key, name, group in foods:
    row = by_key[key]
    out_row = []
    for field in fields:
        if field == "id": out_row.append(f"afcd-{key}")
        elif field == "name": out_row.append(name)
        elif field == "group": out_row.append(group)
        elif field == "energyKcal":
            kilojoules = value(row, energy)
            out_row.append(round(kilojoules / 4.184, 1) if kilojoules is not None else None)
        elif field == "omega3G":
            parts = [value(row, head) for head, _ in omega3]
            out_row.append(round(sum(p / d for p, (_, d) in zip(parts, omega3)), 3)
                           if all(p is not None for p in parts) else None)
        elif field in columns:
            out_row.append(value(row, columns[field]))
        else:
            out_row.append(None)  # FSANZ gives no NSP fibre
    rows.append(out_row)
    print(key, by_key[key][where["Food Name"]], "->", name)

json.dump({
    "edition": "Australian Food Composition Database - Release 3 (December 2025), Food Standards Australia New "
               "Zealand (FSANZ)",
    "source": "https://www.foodstandards.gov.au/science-data/food-nutrient-databases/afcd/data-files",
    "sourceSHA256": hashlib.sha256(open(src, "rb").read()).hexdigest(),
    "licence": "Food Standards Australia New Zealand Data User Licence Agreement (based on Creative Commons "
               "Attribution-ShareAlike 3.0 Australia): "
               "https://www.foodstandards.gov.au/science-data/monitoringnutrients/afcd/datauserlicenceagreement. "
               "This file is a work derived from the Australian Food Composition Database and is distributed under "
               "the same licence. FSANZ does not endorse this app.",
    "limitationOfData": "There are limitations associated with food composition databases. Food composition data "
                        "used in the database or databases may represent an average of the nutrient content of a "
                        "particular sample of foods and ingredients, determined at a particular time. The nutrient "
                        "composition of foods and ingredients can vary substantially between batches and brands "
                        "because of a number of factors, including changes in season, processing practices and "
                        "ingredient source, and methods of calculation.",
    "australianData": "This work is based on Australian data, and Australian data may not be appropriate for use "
                      "in other countries.",
    "changes": "Changes made: 3 foods only (Public Food Keys in each id, after 'afcd-'); names reworded in UK "
               "English, ending '(Australia)' (FSANZ: 'Paste, green curry, commercial'; 'Paste, shrimp'; "
               "'Cream, sour, light (~18% fat)'); energy converted from kJ (with dietary fibre) to kcal at 4.184 kJ "
               "a kcal; omega-3 = 18:3 + 18:4 + EPA + DPA + DHA in grams; columns renamed to this file's fields.",
    "note": "Foods CoFID lacks (owner's choice C, 9 Dec 2026). Made by tools/make-afcd-foods.py.",
    "fields": fields,
    "foods": rows,
}, open(out, "w"), indent=1)
print(json.dumps(rows))
