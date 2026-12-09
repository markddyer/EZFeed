"""Builds EZFeedRules/CoFID/extra-foods.json from USDA FoodData Central records (SR Legacy, public domain).

Foods CoFID lacks (owner's choices A and C, 9 Dec 2026). Save each record first, then run:
  curl -s "https://api.nal.usda.gov/fdc/v1/food/<FDC ID>?api_key=DEMO_KEY" -o <dir>/food-<FDC ID>.json
(The API's DEMO_KEY allows about 30 calls an hour. The SR Legacy CSV download gives the same figures.)
  python3 tools/make-extra-foods.py <dir> EZFeedCore/Sources/EZFeedRules/CoFID/cofid-2021.json \\
      EZFeedCore/Sources/EZFeedRules/CoFID/extra-foods.json
"""
import json, sys

src, cofid, out = sys.argv[1], sys.argv[2], sys.argv[3]
fields = json.load(open(cofid))["fields"]
foods = [
    (174531, "Sauce, fish, ready-to-serve (USDA)", "WCN"),
    (174529, "Sauce, oyster, ready-to-serve (USDA)", "WCN"),
    # Owner's choice C (9 Dec 2026): Thai recipes; CoFID has no lemongrass.
    (168573, "Lemon grass (citronella), raw (USDA)", "DG"),
    # Sixth accuracy test (9 Dec 2026): "nut butter (we used almond)" found no food; CoFID has no almond butter.
    (168588, "Nuts, almond butter, plain, without salt added (USDA)", "GA"),
]
# Our field -> USDA nutrient number. Carbohydrate is USDA's "by difference" less fibre, as CoFID counts it.
by_number = {
    "energyKcal": "208", "proteinG": "203", "fatG": "204", "saturatesG": "606", "sugarsG": "269",
    "fibreAOACG": "291", "sodiumMg": "307", "potassiumMg": "306", "calciumMg": "301", "magnesiumMg": "304",
    "phosphorusMg": "305", "ironMg": "303", "copperMg": "312", "zincMg": "309", "seleniumUg": "317",
    "retinolUg": "319", "vitaminAUg": "320", "vitaminDUg": "328", "vitaminEMg": "323", "thiaminMg": "404",
    "riboflavinMg": "405", "niacinMg": "406", "vitaminB6Mg": "415", "vitaminB12Ug": "418", "folateUg": "417",
    "vitaminCMg": "401",
}
omega3 = ["619", "627", "629", "631", "621"]  # 18:3, 18:4, EPA, DPA, DHA
rows = []
for fdc, name, group in foods:
    record = json.load(open(f"{src}/food-{fdc}.json"))
    amounts = {n["nutrient"]["number"]: n["amount"] for n in record["foodNutrients"] if "amount" in n}
    row = []
    for field in fields:
        if field == "id": row.append(f"usda-{fdc}")
        elif field == "name": row.append(name)
        elif field == "group": row.append(group)
        elif field == "carbohydrateG":
            row.append(round(amounts["205"] - amounts.get("291", 0), 3))
        elif field == "omega3G":
            row.append(round(sum(amounts.get(n, 0) for n in omega3), 3) if all(n in amounts for n in omega3) else None)
        elif field in by_number:
            row.append(amounts.get(by_number[field]))
        else:
            row.append(None)  # not measured (iodine, older NSP fibre): unknown, never zero
    rows.append(row)
json.dump({
    "edition": "USDA FoodData Central, SR Legacy (published 1 April 2019)",
    "licence": "Public domain (CC0 1.0): U.S. Department of Agriculture, Agricultural Research Service",
    "note": "Foods CoFID lacks (owner's choices A and C, 9 Dec 2026). FDC IDs in each id. Carbohydrate = USDA by "
            "difference less fibre (as CoFID). Omega-3 = 18:3 + 18:4 + EPA + DPA + DHA. Iodine not measured.",
    "fields": fields,
    "foods": rows,
}, open(out, "w"), indent=1)
print(json.dumps(rows, indent=None))
