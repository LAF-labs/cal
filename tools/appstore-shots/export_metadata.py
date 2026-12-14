#!/usr/bin/env python3
"""Writes the App Store product page as fastlane `deliver` files, from docs/appstore/listings/<locale>.md.

    python3 -I tools/appstore-shots/export_metadata.py [--not-first-version] [--privacy not-collected]

Output (nothing is uploaded; see tools/appstore-shots/upload.sh):
  docs/appstore/metadata/<asc-locale>/{name,subtitle,promotional_text,description,keywords,support_url,
                                       marketing_url,privacy_url[,release_notes]}.txt
  docs/appstore/metadata/{copyright,primary_category,secondary_category}.txt
  docs/appstore/metadata/review_information/notes.txt          (app-review-answers.md §4)
  docs/appstore/deliver/app_rating_config.json                   (age rating: all None/No → 4+)
  docs/appstore/deliver/app_privacy_details.json                 (App Privacy, for upload_app_privacy_details)

The listings are the only source of copy: edit them, then rerun. The listing check runs first and stops the
export on a failure. Version 1.0 can't carry "What's New", so release_notes.txt is only written with
--not-first-version.
"""
import argparse, json, os, re, shutil, subprocess, sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import listings

ROOT = listings.ROOT
META = os.path.join(ROOT, "docs/appstore/metadata")
DELIVER = os.path.join(ROOT, "docs/appstore/deliver")
REVIEW = os.path.join(ROOT, "docs/appstore/app-review-answers.md")

# Listing file -> App Store Connect locale code (fastlane deliver uses the same codes).
ASC_LOCALE = {"en-US": "en-US", "en-GB": "en-GB", "ko": "ko", "ja": "ja", "zh-Hans": "zh-Hans",
              "zh-Hant": "zh-Hant", "es-MX": "es-MX", "es-ES": "es-ES", "fr": "fr-FR", "de": "de-DE",
              "pt-BR": "pt-BR", "it": "it"}

# Store-wide fields (store-listing.md, CHECKLIST § E–F). LEGAL_NAME is the owner's to fill in.
STORE = {
    "support_url": "https://laf-labs.github.io/cal/support/",
    "marketing_url": "https://laf-labs.github.io/cal/",
    "privacy_url": "https://laf-labs.github.io/cal/privacy/",
    "copyright": "2026 Yanggyun Kim",
    "primary_category": "PRODUCTIVITY",
    "secondary_category": "LIFESTYLE",
}

# Age rating (app-review-answers.md §2): every question None / No → 4+. Keys as fastlane deliver documents
# them for the 2025 questionnaire; check against `fastlane deliver` once before the first upload.
RATING = {
    **{k: "NONE" for k in [
        "alcoholTobaccoOrDrugUseOrReferences", "contests", "gamblingSimulated", "gunsOrOtherWeapons",
        "horrorOrFearThemes", "matureOrSuggestiveThemes", "medicalOrTreatmentInformation",
        "profanityOrCrudeHumor", "sexualContentGraphicAndNudity", "sexualContentOrNudity",
        "violenceCartoonOrFantasy", "violenceRealistic", "violenceRealisticProlongedGraphicOrSadistic"]},
    **{k: False for k in [
        "advertising", "ageAssurance", "gambling", "healthOrWellnessTopics", "lootBox", "messagingAndChat",
        "parentalControls", "unrestrictedWebAccess", "userGeneratedContent"]},
    "kidsAgeBand": None,
}

# App Privacy (app-review-answers.md §1). Owner-approved 2026-12-14: Location › Coarse Location, App Functionality,
# not linked to you, not used for tracking (weather; matches App/PrivacyInfo.xcprivacy). "not-collected" is kept only
# for reference — don't use it while the app declares coarse location.
PRIVACY = {
    "not-collected": [{"data_protections": ["DATA_NOT_COLLECTED"]}],
    "coarse-location": [{"category": "COARSE_LOCATION", "purposes": ["APP_FUNCTIONALITY"],
                         "data_protections": ["DATA_NOT_LINKED_TO_YOU"]}],
}


def review_notes():
    text = open(REVIEW, encoding="utf-8").read()
    sec = text.split("## 4.", 1)[1]
    m = re.search(r"```\n(.*?)\n```", sec, re.S)
    return m.group(1).strip() if m else ""


def write(path, value):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with open(path, "w", encoding="utf-8") as f:
        f.write(value.strip() + "\n")


def stage_shots(sizes):
    """framed/<locale>/<size>in/NN-screen.png → upload/<asc-locale>/NN-screen_<size>in.png (deliver reads the
    display type from the pixel size and keeps file-name order)."""
    framed = os.path.join(ROOT, "docs/appstore/screenshots/framed")
    up = os.path.join(ROOT, "docs/appstore/screenshots/upload")
    shutil.rmtree(up, ignore_errors=True)
    missing = []
    for loc in listings.locales():
        for size in sizes:
            src = os.path.join(framed, loc, f"{size}in")
            pngs = sorted(f for f in os.listdir(src) if f.endswith(".png")) if os.path.isdir(src) else []
            if len(pngs) != 6:
                missing.append(f"{loc} {size}\" ({len(pngs)}/6)")
                continue
            dst = os.path.join(up, ASC_LOCALE[loc])
            os.makedirs(dst, exist_ok=True)
            for f in pngs:
                shutil.copyfile(os.path.join(src, f), os.path.join(dst, f[:-4] + f"_{size}in.png"))
    if missing:
        sys.exit("framed shots missing: " + ", ".join(missing) + " (tools/appstore-shots/release.sh)")
    print(f"screenshots staged: {len(listings.locales())} locales × {len(sizes)} sizes × 6 → "
          f"{os.path.relpath(up, ROOT)}")


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--not-first-version", action="store_true", help="also write release_notes.txt")
    ap.add_argument("--privacy", choices=sorted(PRIVACY), default="coarse-location")
    ap.add_argument("--stage-shots", metavar="SIZES", help='also copy framed shots, e.g. "6.9 6.3", into '
                    "docs/appstore/screenshots/upload/<asc-locale>/ (fails if a locale or size is missing)")
    a = ap.parse_args()

    subprocess.run([sys.executable, "-I", os.path.join(ROOT, "tools/appstore-shots/check_listings.py")], check=True)

    shutil.rmtree(META, ignore_errors=True)
    for loc in listings.locales():
        d = listings.load(loc)
        out = os.path.join(META, ASC_LOCALE[loc])
        files = {"name": d["name"], "subtitle": d["subtitle"], "promotional_text": d["promo"],
                 "description": d["description"], "keywords": d["keywords"],
                 "support_url": STORE["support_url"], "marketing_url": STORE["marketing_url"],
                 "privacy_url": STORE["privacy_url"]}
        if a.not_first_version:
            files["release_notes"] = d["whatsnew"]
        for k, v in files.items():
            write(os.path.join(out, k + ".txt"), v)
    for k in ("copyright", "primary_category", "secondary_category"):
        write(os.path.join(META, k + ".txt"), STORE[k])
    notes = review_notes()
    if not notes or len(notes) > 4000:
        sys.exit(f"review notes: {len(notes)} characters (App Store Connect allows 1–4000)")
    write(os.path.join(META, "review_information", "notes.txt"), notes)

    os.makedirs(DELIVER, exist_ok=True)
    json.dump(RATING, open(os.path.join(DELIVER, "app_rating_config.json"), "w"), indent=2)
    json.dump(PRIVACY[a.privacy], open(os.path.join(DELIVER, "app_privacy_details.json"), "w"), indent=2)

    if a.stage_shots:
        stage_shots(a.stage_shots.split())

    n = len(listings.locales())
    print(f"metadata: {n} locales → {os.path.relpath(META, ROOT)} · privacy: {a.privacy} · "
          f"release notes: {'yes' if a.not_first_version else 'no (1.0)'}")
    todo = [k for k, v in STORE.items() if "LEGAL_NAME" in v]
    if todo:
        print("still to fill in before upload: " + ", ".join(todo) + " (STORE in export_metadata.py)")


if __name__ == "__main__":
    main()
