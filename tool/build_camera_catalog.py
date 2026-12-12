#!/usr/bin/env python3
"""
Generates STILL.'s data-driven Photographic Heritage Camera Catalogue:
  - assets/catalogs/cameras.json
  - lib/core/catalog/camera_data.dart
  - docs/heritage/CAMERA_PROVENANCE.md

Every entry preserves verified historical metadata (introduction year, format,
lens mount, recommended lenses, film compatibility, heritage collections, and
source reference) while explicitly distinguishing software rendering from real
camera hardware.
"""

from __future__ import annotations

import json
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent

# Film-ID pools matching ProfileCatalog + FilmStockCatalog
FUJI_GEN5 = [
    "jp_documentary_chrome", "jp_nostalgia_negative", "jp_amber_nostalgia",
    "jp_reala_ace", "jp_everyday_balanced", "jp_vivid_landscape",
    "jp_soft_portrait", "jp_cinema_soft", "jp_eterna_bleach",
    "jp_expressive_mono", "jp_monochrome", "jp_sepia",
]
FUJI_GEN5_NO_REALA = [f for f in FUJI_GEN5 if f != "jp_reala_ace"]
FUJI_GEN4 = [f for f in FUJI_GEN5_NO_REALA if f != "jp_amber_nostalgia"]
FUJI_GEN3 = [f for f in FUJI_GEN4 if f not in ("jp_nostalgia_negative", "jp_eterna_bleach")]
FUJI_GEN1 = ["jp_everyday_balanced", "jp_vivid_landscape", "jp_soft_portrait", "jp_monochrome", "jp_sepia"]

LEICA_DIG_FULL = [
    "de_standard_rich", "de_vivid_contrast", "de_natural",
    "de_street_depth", "de_soft_warm", "de_monochrome_detail",
]
LEICA_DIG_CORE = ["de_standard_rich", "de_vivid_contrast", "de_natural", "de_monochrome_detail"]
LEICA_MONO = ["de_monochrome_detail", "jp_expressive_mono", "an_trix_400", "an_mono_400"]

HASSY_DIG = ["nd_natural", "nd_portrait", "nd_landscape", "nd_editorial", "nd_fine_tonality", "nd_bw"]
DIG_CLASSIC = ["nd_natural", "de_standard_rich", "de_vivid_contrast", "de_soft_warm", "nd_portrait", "nd_landscape", "de_monochrome_detail"]
RICOH_DIG = ["de_street_depth", "de_monochrome_detail", "jp_documentary_chrome", "de_standard_rich", "an_trix_400"]

FILM_135 = [
    "an_portrait_400", "an_portrait_160", "an_portrait_800", "an_golden_200",
    "an_everyday_400", "an_vivid_100", "an_trix_400", "an_pro_400h",
    "an_verde_400", "an_tungsten_800", "an_mono_400", "an_mono_3200",
]
FILM_120 = [f for f in FILM_135 if f not in ("an_everyday_400", "an_verde_400")]
FILM_INSTANT = ["an_portrait_400", "an_golden_200", "an_pro_400h", "an_mono_400", "an_disposable_flash"]
FILM_4X5 = ["an_portrait_160", "an_portrait_400", "an_vivid_100", "an_trix_400", "an_mono_400", "an_pro_400h"]

# Curated collection names (Section 4)
C_ICONS = "The Icons"
C_MF = "Medium Format Legends"
C_STREET = "Street Photography"
C_FASHION = "Fashion & Editorial"
C_RF = "Classic Rangefinders"
C_PNS = "Vintage Point-and-Shoot"
C_SLR = "Professional SLRs"
C_JP = "Japanese Film Cameras"
C_PANO = "Cinematic & Panoramic"
C_INSTANT = "Instant Photography"
C_EXP = "Experimental Photography"
C_LF = "Large Format"
C_DIG = "Modern Digital"


# Verified digital stills-only bodies (genuinely no video recording on the real camera)
DIGITAL_STILLS_ONLY = {
    "leica_m8", "leica_m9", "leica_m10", "leica_m10r", "leica_m10_mono",
    "leica_m11", "leica_m11p", "leica_m11_mono",
    "hassy_x1dii50c", "hassy_x2d100c", "hassy_907x",
    "canon_5d", "nikon_d700", "ricoh_gr_digital",
}


def cam(
    id: str,
    mfg: str,
    model: str,
    short: str,
    year: int,
    ctype: str,
    cat: str,
    fmt_label: str,
    formats: list[str],
    mount: str,
    lenses: list[str],
    cols: list[str],
    exp: str,
    aspect: str,
    frame: str,
    films: list[str],
    default_film: str,
    sil: str,
    desc: str,
    best_for: str,
    ref: str,
    *,
    fixed: bool = False,
    mono: bool = False,
    aspects: list[str] | None = None,
    rendering: dict | None = None,
    notes: str = "",
) -> dict:
    supports_video = (cat == "digital") and (id not in DIGITAL_STILLS_ONLY)
    if supports_video:
        video_note = f"{model} supports digital video recording; STILL. applies its colour rendering live to your smartphone's GPU video pipeline."
    elif cat == "digital":
        video_note = f"The real {model} is a dedicated stills-only digital camera. Enable Creative Video Simulation to record video with its look."
    else:
        video_note = f"The real {model} is an analogue still film camera. Enable Creative Video Simulation to record film-styled video on your smartphone."
    return {
        "id": id,
        "manufacturer": mfg,
        "supportsPhoto": True,
        "supportsVideo": supports_video,
        "supportsProPhoto": True,
        "supportsProVideo": supports_video,
        "videoCapabilityNote": video_note,
        "modelName": model,
        "shortModelName": short,
        "introYear": year,
        "cameraType": ctype,
        "category": cat,
        "filmFormatLabel": fmt_label,
        "filmFormats": formats,
        "mountSystem": mount,
        "fixedLens": fixed,
        "recommendedLenses": lenses,
        "collections": cols,
        "experience": exp,
        "recommendedAspect": aspect,
        "supportedAspects": aspects or [aspect],
        "recommendedFramePresetId": frame,
        "compatibleFilmIds": films,
        "defaultFilmId": default_film,
        "silhouette": sil,
        "monochromeOnly": mono,
        "description": desc,
        "bestFor": best_for,
        "historicalNotes": notes or f"Introduced in {year}. {mount} system ({fmt_label}).",
        "sourceReference": ref,
        "baseRendering": rendering or {},
    }


def build_cameras() -> list[dict]:
    items: list[dict] = []

    # =========================================================================
    # A. HASSELBLAD (23 models — V-system, 200-series focal plane, SWC, XPan, H, X)
    # =========================================================================
    v_lenses = ["Zeiss Planar 80mm f/2.8 C/CF", "Zeiss Distagon 50mm f/4", "Zeiss Sonnar 150mm f/4", "Zeiss Sonnar 250mm f/5.6"]
    fe_lenses = [
        "Zeiss Planar 110mm f/2 FE",
        "Zeiss Planar 80mm f/2.8 FE",
        "Zeiss Distagon 50mm f/2.8 FE",
        "Zeiss Sonnar 150mm f/2.8 FE",
        "Zeiss Tele-Tessar 250mm f/4 FE",
        "Zeiss Planar 80mm f/2.8 CF",
    ]
    h_lenses = ["HC 80mm f/2.8", "HC 50mm f/3.5 II", "HC 100mm f/2.2", "HC 150mm f/3.2"]
    x_lenses = ["XCD 55mm f/2.5V", "XCD 38mm f/2.5V", "XCD 90mm f/2.5V", "XCD 28mm f/4P"]
    xpan_lenses = ["Hasselblad 45mm f/4", "Hasselblad 30mm f/5.6", "Hasselblad 90mm f/4"]
    href = "https://www.hasselblad.com/about/history/"

    # Special priority flagship: Hasselblad 205FCC
    items.append(cam(
        "hassy_205fcc", "hasselblad", "Hasselblad 205FCC", "205FCC", 1995,
        "Medium-Format Focal-Plane SLR", "analogue", "120 Medium Format (6×6)", ["120"],
        "Hasselblad V (F / FE / C / CF)", fe_lenses,
        [C_ICONS, C_MF, C_FASHION], "mediumFormat", "r1x1", "hasselblad_square_fine_art",
        FILM_120, "an_portrait_400", "mediumFormatCube",
        "Zone-system spot-metering 6×6 flagship designed for fast FE glass and editorial portraiture.",
        "Editorial portraiture, fashion, fine-art landscapes and classic B&W.",
        "https://www.hasselbladhistorical.eu/HW/HW205FCC.aspx",
        aspects=["r1x1", "r6x45", "r6x7"],
        rendering={"highlightSoftness": 16, "clarity": 6, "grainScale": 0.80, "contrast": 0.02},
        notes="1995 focal-plane V-system pinnacle with 1/2000s shutter, Zone-mode spot meter, A12/A16/E12 interchangeable film magazines, and native support for Zeiss F/FE (including Planar 110mm f/2) as well as C/CF lenses.",
    ))
    items.append(cam(
        "hassy_500cm", "hasselblad", "Hasselblad 500C/M", "500C/M", 1970,
        "Medium-Format Leaf-Shutter SLR", "analogue", "120 Medium Format (6×6)", ["120"],
        "Hasselblad V (C / CF / CFi / CFE)", v_lenses,
        [C_ICONS, C_MF, C_FASHION], "mediumFormat", "r1x1", "hasselblad_editorial",
        FILM_120, "an_portrait_400", "mediumFormatCube",
        "Iconic 6×6 mechanical medium-format SLR with interchangeable screens and film backs.",
        "Square portraits, fine-art studies and deliberate landscapes.", href,
        aspects=["r1x1", "r6x45"],
        rendering={"highlightSoftness": 14, "grainScale": 0.85},
    ))
    items.append(cam(
        "hassy_503cw", "hasselblad", "Hasselblad 503CW", "503CW", 1996,
        "Medium-Format Leaf-Shutter SLR", "analogue", "120 Medium Format (6×6)", ["120"],
        "Hasselblad V (CF / CFi / CFE)", v_lenses,
        [C_MF, C_FASHION], "mediumFormat", "r1x1", "hasselblad_editorial",
        FILM_120, "an_pro_400h", "mediumFormatCube",
        "Refined late V-system 6×6 body with gliding mirror and TTL flash metering.",
        "Editorial portraiture, weddings and soft daylight scenes.", href,
        aspects=["r1x1", "r6x45"],
        rendering={"highlightSoftness": 12, "clarity": 4, "grainScale": 0.80},
    ))
    items.append(cam(
        "hassy_x2d100c", "hasselblad", "Hasselblad X2D 100C", "X2D 100C", 2022,
        "Digital Medium-Format Mirrorless", "digital", "Digital Medium-Format Style (4:3)", ["digital"],
        "Hasselblad XCD", x_lenses,
        [C_ICONS, C_MF, C_DIG, C_FASHION], "mediumFormat", "r4x3", "hasselblad_editorial",
        HASSY_DIG, "nd_natural", "mediumFormatModern",
        "Natural colours, gentle tonal transitions and refined editorial photographs.",
        "Portraits, landscapes and architectural photography.", "https://www.hasselblad.com/x-system/x2d-100c/",
        rendering={"highlightSoftness": 14, "grainScale": 0.60},
    ))
    items.append(cam(
        "hassy_x1dii50c", "hasselblad", "Hasselblad X1D II 50C", "X1D II 50C", 2019,
        "Digital Medium-Format Mirrorless", "digital", "Digital Medium-Format Style (4:3)", ["digital"],
        "Hasselblad XCD", x_lenses,
        [C_MF, C_DIG], "mediumFormat", "r4x3", "hasselblad_editorial",
        HASSY_DIG, "nd_portrait", "mediumFormatModern",
        "Organic warmth, silky skin tones and calm gallery contrast.",
        "Natural-light portraits and quiet travel compositions.", href,
        rendering={"temperature": 3, "highlightSoftness": 12, "grainScale": 0.70},
    ))
    items.append(cam(
        "hassy_907x", "hasselblad", "Hasselblad 907X & CFV 100C", "907X CFV", 2024,
        "Modular Digital Back", "digital", "Digital Modular Style (4:3)", ["digital"],
        "Hasselblad XCD / V-System Back", x_lenses + ["Zeiss Planar 80mm f/2.8 CF (V-body)"],
        [C_MF, C_DIG, C_FASHION], "mediumFormat", "r4x3", "hasselblad_editorial",
        HASSY_DIG, "nd_editorial", "modularBack",
        "Clean studio whites, sculpted tones and timeless waist-level modular craft.",
        "Editorial fashion, still life and deliberate compositions.", "https://www.hasselblad.com/x-system/907x-cfv-100c/",
        rendering={"highlightSoftness": 14, "clarity": 6, "grainScale": 0.65},
    ))
    items.append(cam(
        "hassy_xpan", "hasselblad", "Hasselblad XPan", "XPan", 1998,
        "Dual-Format Panoramic Rangefinder", "analogue", "35mm Panoramic (65×24mm)", ["135"],
        "Hasselblad XPan", xpan_lenses,
        [C_ICONS, C_PANO, C_RF], "panoramic", "r65x24", "hasselblad_xpan",
        FILM_135, "an_tungsten_800", "panoramic",
        "Cinematic 65:24 panoramic framing on 35mm film with razor-sharp rangefinder glass.",
        "Wide landscapes, cinema-frame street scenes and nightscapes.", href,
        aspects=["r65x24", "r3x2"],
        rendering={"contrast": 0.04, "highlightSoftness": 8},
    ))
    items.append(cam(
        "hassy_xpan_ii", "hasselblad", "Hasselblad XPan II", "XPan II", 2003,
        "Dual-Format Panoramic Rangefinder", "analogue", "35mm Panoramic (65×24mm)", ["135"],
        "Hasselblad XPan", xpan_lenses,
        [C_PANO, C_RF], "panoramic", "r65x24", "hasselblad_xpan",
        FILM_135, "an_portrait_400", "panoramic",
        "Refined panoramic rangefinder with viewfinder shutter display and multi-exposure.",
        "Cinematic travel, architecture and sweeping coastal frames.", href,
        aspects=["r65x24", "r3x2"],
        rendering={"contrast": 0.03, "highlightSoftness": 10},
    ))
    for hid, name, short, yr, ctype, mount, lenses, cols, desc, best, rend in [
        ("hassy_1600f", "Hasselblad 1600F", "1600F", 1948, "Focal-Plane 6×6 SLR", "Hasselblad 1600F/1000F", ["Kodak Ektar 80mm f/2.8", "Kodak Ektar 135mm f/3.5"], [C_MF], "The original 1948 modular 6×6 SLR with stainless focal-plane shutter.", "Vintage square documentary and classic monochrome.", {"contrast": -0.02, "highlightSoftness": 16, "grainScale": 1.05}),
        ("hassy_1000f", "Hasselblad 1000F", "1000F", 1952, "Focal-Plane 6×6 SLR", "Hasselblad 1600F/1000F", ["Zeiss Tessar 80mm f/2.8", "Zeiss Sonnar 135mm f/3.5"], [C_MF], "Refined 1950s focal-plane 6×6 SLR pairing Swedish mechanics with early Zeiss optics.", "Classic monochrome portraiture and archival reportage.", {"highlightSoftness": 15, "grainScale": 1.0}),
        ("hassy_500c", "Hasselblad 500C", "500C", 1957, "Leaf-Shutter 6×6 SLR", "Hasselblad V (C)", v_lenses, [C_MF], "The landmark 1957 leaf-shutter V-system body that defined studio 6×6.", "Studio portraits, architecture and timeless square compositions.", {"highlightSoftness": 14, "grainScale": 0.90}),
        ("hassy_501cm", "Hasselblad 501CM", "501CM", 1997, "Leaf-Shutter 6×6 SLR", "Hasselblad V (CB/CF/CFi)", v_lenses, [C_MF], "Pure, battery-free late-era mechanical 6×6 with Acute-Matte D brightness.", "Deliberate field photography and natural-light portraits.", {"highlightSoftness": 14, "grainScale": 0.85}),
        ("hassy_500elm", "Hasselblad 500EL/M", "500EL/M", 1971, "Motor-Driven 6×6 SLR", "Hasselblad V (C/CF)", v_lenses, [C_MF, C_FASHION], "Motorised V-system workhorse famed for studio fashion and space-era missions.", "Studio fashion sequences and high-cadence 6×6 portraits.", {"contrast": 0.03, "highlightSoftness": 12, "grainScale": 0.85}),
        ("hassy_2000fcm", "Hasselblad 2000FC/M", "2000FC/M", 1982, "Focal-Plane 6×6 SLR", "Hasselblad V (F/C/CF)", fe_lenses[:4], [C_MF, C_FASHION], "Titanium focal-plane shutter body built for wide-aperture Zeiss F optics.", "Shallow-depth portraits and editorial colour studies.", {"highlightSoftness": 15, "grainScale": 0.85}),
        ("hassy_201f", "Hasselblad 201F", "201F", 1994, "Focal-Plane 6×6 SLR", "Hasselblad V (F/FE/C/CF)", fe_lenses[:4], [C_MF], "Streamlined 200-series focal-plane body accepting fast F/FE lenses.", "Available-light medium-format portraiture.", {"highlightSoftness": 14, "grainScale": 0.85}),
        ("hassy_203fe", "Hasselblad 203FE", "203FE", 1994, "Auto-Exposure 6×6 SLR", "Hasselblad V (FE/F/C/CF)", fe_lenses, [C_MF, C_FASHION], "Fast, centre-weighted aperture-priority 200-series body for fluid shooting.", "Location fashion and candid medium-format editorials.", {"highlightSoftness": 14, "clarity": 4, "grainScale": 0.82}),
        ("hassy_205tcc", "Hasselblad 205TCC", "205TCC", 1991, "Zone-Metering 6×6 SLR", "Hasselblad V (FE/F/C/CF)", fe_lenses, [C_MF, C_FASHION], "Pioneer of Tone & Contrast Control spot metering in the V-system.", "Fine-art landscapes and precision tonal portraiture.", {"highlightSoftness": 16, "clarity": 5, "grainScale": 0.82}),
    ]:
        items.append(cam(
            hid, "hasselblad", name, short, yr, ctype, "analogue", "120 Medium Format (6×6)", ["120"],
            mount, lenses, cols, "mediumFormat", "r1x1", "hasselblad_square_fine_art",
            FILM_120, "an_portrait_400", "mediumFormatCube", desc, best, href,
            aspects=["r1x1", "r6x45"], rendering=rend,
        ))
    # Superwide SWC family (fixed Biogon 38mm f/4.5)
    for hid, name, short, yr, desc in [
        ("hassy_swcm", "Hasselblad SWC/M", "SWC/M", 1980, "Scale-focus superwide 6×6 built around the legendary distortion-free 38mm Biogon."),
        ("hassy_903swc", "Hasselblad 903SWC", "903SWC", 1988, "Refined Biogon 38mm f/4.5 superwide with upgraded viewfinder and bubble level."),
        ("hassy_905swc", "Hasselblad 905SWC", "905SWC", 2001, "Final eco-glass Biogon 38mm f/4.5 superwide prized by architectural photographers."),
    ]:
        items.append(cam(
            hid, "hasselblad", name, short, yr, "Superwide Medium-Format", "analogue", "120 Medium Format (6×6)", ["120"],
            "Fixed Zeiss Biogon 38mm f/4.5", ["Fixed Zeiss Biogon 38mm f/4.5 T*"],
            [C_MF, C_STREET], "mediumFormat", "r1x1", "hasselblad_square_fine_art",
            FILM_120, "an_vivid_100", "mediumFormatCube", desc,
            "Architecture, interiors and expansive square landscapes.", href,
            fixed=True, rendering={"clarity": 10, "sharpness": 8, "grainScale": 0.80},
        ))
    # H-system (H1, H2 film 645; H6D-100c digital)
    items.append(cam(
        "hassy_h1", "hasselblad", "Hasselblad H1", "H1", 2002, "Autofocus 645 SLR", "analogue", "120 Medium Format (6×4.5)", ["120"],
        "Hasselblad HC", h_lenses, [C_MF, C_FASHION], "mediumFormat", "r6x45", "medium_format_white",
        FILM_120, "an_portrait_160", "mediumFormatModern",
        "First autofocus leaf-shutter H-system 645 camera built for modern commercial fashion.",
        "Studio fashion, editorial portraits and commercial work.", href,
        rendering={"highlightSoftness": 12, "clarity": 6, "grainScale": 0.80},
    ))
    items.append(cam(
        "hassy_h2", "hasselblad", "Hasselblad H2", "H2", 2005, "Autofocus 645 SLR", "analogue", "120 Medium Format (6×4.5)", ["120"],
        "Hasselblad HC", h_lenses, [C_MF, C_FASHION], "mediumFormat", "r6x45", "medium_format_white",
        FILM_120, "an_portrait_400", "mediumFormatModern",
        "Refined H-system 645 body bridging 120 film magazines and digital backs.",
        "Fashion editorials and location portraiture.", href,
        rendering={"highlightSoftness": 12, "clarity": 6, "grainScale": 0.80},
    ))
    items.append(cam(
        "hassy_h6d100c", "hasselblad", "Hasselblad H6D-100c", "H6D-100c", 2016, "Digital Medium-Format SLR", "digital",
        "Digital Medium-Format Style (4:3)", ["digital"], "Hasselblad HC / HCD", h_lenses,
        [C_MF, C_FASHION, C_DIG], "mediumFormat", "r4x3", "hasselblad_editorial",
        HASSY_DIG, "nd_editorial", "mediumFormatModern",
        "Commercial studio powerhouse prized for neutral skin and smooth highlight roll-off.",
        "High-end studio fashion, still life and architecture.", href,
        rendering={"highlightSoftness": 14, "clarity": 8, "grainScale": 0.55},
    ))

    # =========================================================================
    # B. LEICA (29 models — Barnack, M film, M digital, Monochrom, Q, SL, R, Compacts)
    # =========================================================================
    m_lenses = ["Summicron-M 35mm f/2", "Summilux-M 50mm f/1.4", "Elmarit-M 28mm f/2.8", "Summicron-M 90mm f/2"]
    ltm_lenses = ["Elmar 50mm f/3.5", "Summar 50mm f/2", "Summaron 35mm f/3.5"]
    sl_lenses = ["APO-Summicron-SL 35mm f/2", "APO-Summicron-SL 50mm f/2", "Vario-Elmarit-SL 24-70mm f/2.8"]
    r_lenses = ["Summicron-R 50mm f/2", "Elmarit-R 28mm f/2.8", "Summilux-R 80mm f/1.4"]
    lref = "https://leica-camera.com/en-int/photography/cameras"

    # Existing 8 Leica IDs preserved verbatim
    items.append(cam(
        "leica_m11", "leica", "Leica M11", "M11", 2022, "Digital Rangefinder", "digital", "Digital Rangefinder (3:2)", ["digital"],
        "Leica M", m_lenses, [C_ICONS, C_RF, C_STREET, C_DIG], "rangefinder", "r3x2", "leica_minimal",
        LEICA_DIG_FULL, "de_standard_rich", "classicRangefinder",
        "Rich contrast, expressive shadows and refined documentary colour.",
        "Street photography, portraits and visual storytelling.", lref,
        rendering={"contrast": 0.06, "clarity": 8, "grainScale": 0.80},
    ))
    items.append(cam(
        "leica_m10", "leica", "Leica M10", "M10", 2017, "Digital Rangefinder", "digital", "Digital Rangefinder (3:2)", ["digital"],
        "Leica M", m_lenses, [C_RF, C_STREET, C_DIG], "rangefinder", "r3x2", "leica_minimal",
        LEICA_DIG_CORE, "de_standard_rich", "classicRangefinder",
        "Classic slim digital M body with warm rangefinder tonality.",
        "Reportage, travel and candid portraits.", lref,
        rendering={"temperature": 3, "contrast": 0.04, "highlightSoftness": 8},
    ))
    items.append(cam(
        "leica_m11_mono", "leica", "Leica M11 Monochrom", "M11 MONO", 2023, "Monochrome Rangefinder", "digital",
        "Dedicated Monochrome Style (3:2)", ["digital"], "Leica M", m_lenses,
        [C_ICONS, C_RF, C_STREET, C_DIG], "rangefinder", "r3x2", "leica_monochrome",
        LEICA_MONO, "de_monochrome_detail", "classicRangefinder",
        "Pure black-and-white photography with luminous tonal acuity.",
        "High-contrast street scenes, architecture and dramatic portraits.", lref,
        mono=True, rendering={"clarity": 12, "sharpness": 10, "grainScale": 0.90},
    ))
    items.append(cam(
        "leica_q3", "leica", "Leica Q3", "Q3", 2023, "Fixed-Lens Digital Compact", "digital", "Digital Full-Frame Style (3:2)", ["digital"],
        "Fixed Summilux 28mm f/1.7", ["Fixed Summilux 28mm f/1.7 ASPH."],
        [C_ICONS, C_STREET, C_DIG], "standard", "r3x2", "leica_minimal",
        LEICA_DIG_FULL, "de_street_depth", "compactRangefinder",
        "Crisp modern 28mm street compact with rich micro-contrast.",
        "Everyday city walks, travel and environmental portraits.", lref,
        fixed=True, rendering={"contrast": 0.04, "saturation": 0.03, "clarity": 6},
    ))
    items.append(cam(
        "leica_q2", "leica", "Leica Q2", "Q2", 2019, "Fixed-Lens Digital Compact", "digital", "Digital Full-Frame Style (3:2)", ["digital"],
        "Fixed Summilux 28mm f/1.7", ["Fixed Summilux 28mm f/1.7 ASPH."],
        [C_STREET, C_DIG], "standard", "r3x2", "leica_minimal",
        LEICA_DIG_CORE, "de_standard_rich", "compactRangefinder",
        "Weather-sealed 28mm compact with punchy atmospheric contrast.",
        "Moody street photography and monochrome reportage.", lref,
        fixed=True, rendering={"contrast": 0.05, "shadowTone": -0.04},
    ))
    items.append(cam(
        "leica_sl3", "leica", "Leica SL3", "SL3", 2024, "Full-Frame Mirrorless", "digital", "Digital Mirrorless (3:2)", ["digital"],
        "Leica L-Mount", sl_lenses, [C_DIG, C_FASHION], "standard", "r3x2", "leica_minimal",
        LEICA_DIG_FULL, "de_natural", "slrMirrorless",
        "Clean, authoritative editorial colour with neutral precision.",
        "Studio portraits, fashion and architectural documentation.", lref,
        rendering={"clarity": 8, "highlightSoftness": 6, "grainScale": 0.75},
    ))
    items.append(cam(
        "leica_m6", "leica", "Leica M6", "M6", 1984, "35mm Film Rangefinder", "analogue", "35mm Film (36×24mm)", ["135"],
        "Leica M", m_lenses, [C_ICONS, C_RF, C_STREET], "rangefinder", "r3x2", "fujifilm_date",
        FILM_135, "an_portrait_400", "classicRangefinder",
        "Timeless metered 35mm rangefinder loved by street and documentary photographers.",
        "Analogue street photography, travel rolls and portraits.", lref,
        rendering={"highlightSoftness": 10, "grainScale": 1.05},
    ))
    items.append(cam(
        "leica_m3", "leica", "Leica M3", "M3", 1954, "35mm Film Rangefinder", "analogue", "35mm Film (36×24mm)", ["135"],
        "Leica M", ["Summicron 50mm f/2 Rigid", "Summilux 50mm f/1.4", "Elmarit 90mm f/2.8"],
        [C_ICONS, C_RF, C_STREET], "rangefinder", "r3x2", "contact_film",
        FILM_135, "an_trix_400", "classicRangefinder",
        "The 1954 icon that defined 35mm rangefinder craft with its 0.91× viewfinder.",
        "Classic 50mm documentary B&W and colour photojournalism.", lref,
        rendering={"contrast": 0.05, "highlightSoftness": 12, "grainScale": 1.10},
    ))
    # Additional 21 Leica models
    for lid, name, short, yr, ctype, cat, fmt_l, fmts, mount, lenses, cols, exp, frame, films, def_f, sil, fixed, mono, desc, best, rend in [
        ("leica_ii", "Leica II", "II", 1932, "Screw-Mount Rangefinder", "analogue", "35mm Film (36×24mm)", ["135"], "Leica M39 (LTM)", ltm_lenses, [C_RF], "rangefinder", "contact_film", FILM_135, "an_trix_400", "classicRangefinder", False, False, "First Leica with a built-in coupled rangefinder (1932).", "Vintage 35mm monochrome and classic reportage.", {"highlightSoftness": 14, "grainScale": 1.15}),
        ("leica_iii", "Leica III", "III", 1933, "Screw-Mount Rangefinder", "analogue", "35mm Film (36×24mm)", ["135"], "Leica M39 (LTM)", ltm_lenses, [C_RF], "rangefinder", "contact_film", FILM_135, "an_mono_400", "classicRangefinder", False, False, "Slow-speed dial Barnack Leica built for compact street reportage.", "Candid 35mm monochrome and vintage street work.", {"highlightSoftness": 14, "grainScale": 1.12}),
        ("leica_iiif", "Leica IIIf", "IIIf", 1950, "Screw-Mount Rangefinder", "analogue", "35mm Film (36×24mm)", ["135"], "Leica M39 (LTM)", ltm_lenses, [C_RF, C_STREET], "rangefinder", "contact_film", FILM_135, "an_trix_400", "classicRangefinder", False, False, "Classic 1950s red-dial Barnack rangefinder with flash sync.", "Pocketable 35mm reportage and travel rolls.", {"highlightSoftness": 12, "grainScale": 1.08}),
        ("leica_m2", "Leica M2", "M2", 1958, "35mm Film Rangefinder", "analogue", "35mm Film (36×24mm)", ["135"], "Leica M", m_lenses, [C_RF, C_STREET], "rangefinder", "leica_minimal", FILM_135, "an_mono_400", "classicRangefinder", False, False, "Pure 0.72× viewfinder built for 35mm street framing.", "35mm street photography and documentary essays.", {"contrast": 0.04, "highlightSoftness": 10}),
        ("leica_m4", "Leica M4", "M4", 1967, "35mm Film Rangefinder", "analogue", "35mm Film (36×24mm)", ["135"], "Leica M", m_lenses, [C_RF, C_STREET], "rangefinder", "leica_minimal", FILM_135, "an_trix_400", "classicRangefinder", False, False, "Quick-load mechanical rangefinder with angled rewind crank.", "Fast-paced street photography and reportage.", {"contrast": 0.04, "highlightSoftness": 10}),
        ("leica_m5", "Leica M5", "M5", 1971, "TTL-Metered Rangefinder", "analogue", "35mm Film (36×24mm)", ["135"], "Leica M", m_lenses, [C_RF], "rangefinder", "leica_minimal", FILM_135, "an_portrait_400", "classicRangefinder", False, False, "First M-body with swinging-arm TTL spot metering.", "Deliberate metered 35mm film photography.", {"highlightSoftness": 10}),
        ("leica_m7", "Leica M7", "M7", 2002, "Aperture-Priority Rangefinder", "analogue", "35mm Film (36×24mm)", ["135"], "Leica M", m_lenses, [C_RF, C_STREET], "rangefinder", "leica_minimal", FILM_135, "an_portrait_400", "classicRangefinder", False, False, "Electronically controlled aperture-priority M-film body for rapid street work.", "Candid travel, weddings and fast street shooting.", {"highlightSoftness": 10}),
        ("leica_mp", "Leica MP", "MP", 2003, "Mechanical Film Rangefinder", "analogue", "35mm Film (36×24mm)", ["135"], "Leica M", m_lenses, [C_ICONS, C_RF, C_STREET], "rangefinder", "leica_minimal", FILM_135, "an_portrait_400", "classicRangefinder", False, False, "Mechanical perfection — brass top plate, flare-free finder, enduring craft.", "Lifelong street, portrait and travel film work.", {"contrast": 0.03, "highlightSoftness": 10}),
        ("leica_ma", "Leica M-A", "M-A", 2014, "Pure Mechanical Rangefinder", "analogue", "35mm Film (36×24mm)", ["135"], "Leica M", m_lenses, [C_RF, C_STREET], "rangefinder", "contact_film", FILM_135, "an_mono_400", "classicRangefinder", False, False, "Zero electronics, zero meter — pure mechanical exposure intuition.", "Unfiltered monochrome and colour-negative street work.", {"contrast": 0.04, "highlightSoftness": 10}),
        ("leica_m8", "Leica M8", "M8", 2006, "CCD Digital Rangefinder", "digital", "Digital CCD Style (3:2)", ["digital"], "Leica M", m_lenses, [C_RF, C_DIG], "rangefinder", "leica_minimal", LEICA_DIG_FULL, "de_soft_warm", "classicRangefinder", False, False, "First digital M with distinctive crisp CCD micro-contrast.", "Architectural detail and classic digital reportage.", {"contrast": 0.05, "clarity": 10, "temperature": 4}),
        ("leica_m9", "Leica M9", "M9", 2009, "Full-Frame CCD Rangefinder", "digital", "Digital CCD Style (3:2)", ["digital"], "Leica M", m_lenses, [C_ICONS, C_RF, C_DIG], "rangefinder", "leica_minimal", LEICA_DIG_CORE, "de_standard_rich", "classicRangefinder", False, False, "Beloved Kodak-CCD colour richness and organic highlight roll-off.", "Warm editorial street, travel and environmental portraits.", {"contrast": 0.06, "saturation": 0.05, "temperature": 5, "clarity": 8}),
        ("leica_m10r", "Leica M10-R", "M10-R", 2020, "High-Res Digital Rangefinder", "digital", "Digital Rangefinder (3:2)", ["digital"], "Leica M", m_lenses, [C_RF, C_DIG], "rangefinder", "leica_minimal", LEICA_DIG_CORE, "de_natural", "classicRangefinder", False, False, "Clean, high-detail digital M with graceful highlight headroom.", "Landscapes, architecture and fine portraiture.", {"clarity": 10, "sharpness": 6, "grainScale": 0.75}),
        ("leica_m10_mono", "Leica M10 Monochrom", "M10 MONO", 2020, "Monochrome Rangefinder", "digital", "Dedicated Monochrome Style (3:2)", ["digital"], "Leica M", m_lenses, [C_RF, C_STREET, C_DIG], "rangefinder", "leica_monochrome", LEICA_MONO, "de_monochrome_detail", "classicRangefinder", False, True, "Dedicated monochrome digital rangefinder with deep velvety shadows.", "Low-light street and dramatic black-and-white essays.", {"clarity": 10, "grainScale": 0.90}),
        ("leica_m11p", "Leica M11-P", "M11-P", 2023, "Documentary Digital Rangefinder", "digital", "Digital Rangefinder (3:2)", ["digital"], "Leica M", m_lenses, [C_RF, C_STREET, C_DIG], "rangefinder", "leica_minimal", LEICA_DIG_FULL, "de_street_depth", "classicRangefinder", False, False, "Discreet red-dot-free M11 built for quiet photojournalism.", "Documentary street work and unassuming travel.", {"contrast": 0.05, "clarity": 8, "grainScale": 0.80}),
        ("leica_q", "Leica Q", "Q", 2015, "Fixed-Lens Digital Compact", "digital", "Digital Full-Frame Style (3:2)", ["digital"], "Fixed Summilux 28mm f/1.7", ["Fixed Summilux 28mm f/1.7 ASPH."], [C_STREET, C_DIG], "standard", "leica_minimal", LEICA_DIG_CORE, "de_standard_rich", "compactRangefinder", True, False, "Original 28mm Summilux full-frame compact with punchy street contrast.", "Candid travel and low-light city walks.", {"contrast": 0.04, "clarity": 6}),
        ("leica_q2_mono", "Leica Q2 Monochrom", "Q2 MONO", 2020, "Monochrome Digital Compact", "digital", "Dedicated Monochrome Style (3:2)", ["digital"], "Fixed Summilux 28mm f/1.7", ["Fixed Summilux 28mm f/1.7 ASPH."], [C_STREET, C_DIG], "standard", "leica_monochrome", LEICA_MONO, "de_monochrome_detail", "compactRangefinder", True, True, "Dedicated monochrome 28mm compact for effortless B&W street photography.", "Rainy streets, stark shadows and moody documentary.", {"clarity": 12, "contrast": 0.04}),
        ("leica_sl2", "Leica SL2", "SL2", 2019, "Full-Frame Mirrorless", "digital", "Digital Mirrorless (3:2)", ["digital"], "Leica L-Mount", sl_lenses, [C_DIG, C_FASHION], "standard", "leica_minimal", LEICA_DIG_CORE, "de_standard_rich", "slrMirrorless", False, False, "Rugged machined full-frame mirrorless with rich tonal separation.", "Commercial portraiture and architectural photography.", {"clarity": 8, "grainScale": 0.78}),
        ("leica_r62", "Leica R6.2", "R6.2", 1992, "Mechanical 35mm SLR", "analogue", "35mm Film (36×24mm)", ["135"], "Leica R", r_lenses, [C_SLR], "standard", "leica_minimal", FILM_135, "an_portrait_400", "slrMirrorless", False, False, "All-mechanical R-mount SLR built to harness cinematic Leica-R glass.", "Portraits, landscapes and deliberate 35mm SLR shooting.", {"highlightSoftness": 10}),
        ("leica_r8", "Leica R8", "R8", 1996, "Electronic 35mm SLR", "analogue", "35mm Film (36×24mm)", ["135"], "Leica R", r_lenses, [C_SLR], "standard", "leica_minimal", FILM_135, "an_vivid_100", "slrMirrorless", False, False, "Sculpted ergonomic R-mount flagship with precision multi-pattern metering.", "Editorial portraits and rich slide-film landscapes.", {"clarity": 6, "highlightSoftness": 8}),
        ("leica_minilux", "Leica Minilux", "Minilux", 1995, "Premium 35mm Compact", "analogue", "35mm Film (36×24mm)", ["135"], "Fixed Summar 40mm f/2.4", ["Fixed Summar 40mm f/2.4"], [C_PNS, C_STREET], "pointAndShoot", "fujifilm_date", FILM_135, "an_golden_200", "pointAndShoot", True, False, "Titanium-clad 40mm point-and-shoot with crisp Summar rendering.", "Candid nights, daily memories and pocket travel.", {"contrast": 0.04, "grainScale": 1.05}),
        ("leica_cm", "Leica CM", "CM", 2003, "Premium 35mm Compact", "analogue", "35mm Film (36×24mm)", ["135"], "Fixed Summarit 40mm f/2.4", ["Fixed Summarit 40mm f/2.4"], [C_PNS, C_STREET], "pointAndShoot", "fujifilm_date", FILM_135, "an_portrait_400", "pointAndShoot", True, False, "Refined titanium 40mm Summarit compact — Leica's final luxury film compact.", "Travel diaries, candid portraits and effortless colour.", {"contrast": 0.03, "highlightSoftness": 8}),
    ]:
        items.append(cam(
            lid, "leica", name, short, yr, ctype, cat, fmt_l, fmts, mount, lenses, cols,
            exp, "r3x2", frame, films, def_f, sil, desc, best, lref,
            fixed=fixed, mono=mono, rendering=rend,
        ))

    # =========================================================================
    # C. FUJIFILM (31 models — Classic film, MF rangefinders, TX pano, X, GFX)
    # =========================================================================
    x_lenses = ["XF 23mm f/1.4 R LM WR", "XF 35mm f/1.4 R", "XF 56mm f/1.2 R WR", "XF 16-55mm f/2.8"]
    gfx_lenses = ["GF 55mm f/1.7 R WR", "GF 80mm f/1.7 R WR", "GF 110mm f/2 R LM WR", "GF 32-64mm f/4"]
    fref = "https://fujifilm-x.com/global/products/cameras/"

    # Existing 7 Fujifilm IDs preserved verbatim
    items.append(cam(
        "fuji_x100vi", "fujifilm", "Fujifilm X100VI", "X100VI", 2024, "Fixed-Lens Digital Compact", "digital", "Digital Compact (3:2)", ["digital"],
        "Fixed Fujinon 23mm f/2", ["Fixed Fujinon 23mm f/2 (35mm eq.)"],
        [C_ICONS, C_STREET, C_DIG], "rangefinder", "r3x2", "fujifilm_classic",
        FUJI_GEN5, "jp_documentary_chrome", "compactRangefinder",
        "Nostalgic colours and timeless everyday photography with full Gen-5 simulations.",
        "Street photography, travel, cafés and daily memories.", fref,
        fixed=True, rendering={"contrast": 0.03, "highlightSoftness": 8, "grainScale": 0.95},
    ))
    items.append(cam(
        "fuji_x100v", "fujifilm", "Fujifilm X100V", "X100V", 2020, "Fixed-Lens Digital Compact", "digital", "Digital Compact (3:2)", ["digital"],
        "Fixed Fujinon 23mm f/2 II", ["Fixed Fujinon 23mm f/2 II (35mm eq.)"],
        [C_ICONS, C_STREET, C_DIG], "rangefinder", "r3x2", "fujifilm_date",
        FUJI_GEN4, "jp_nostalgia_negative", "compactRangefinder",
        "Warm, filmic everyday rendering with soft highlight roll-off.",
        "Candid travel, golden-hour walks and casual snapshots.", fref,
        fixed=True, rendering={"temperature": 4, "highlightSoftness": 12, "grainScale": 1.05},
    ))
    items.append(cam(
        "fuji_xt5", "fujifilm", "Fujifilm X-T5", "X-T5", 2022, "APS-C Digital Mirrorless", "digital", "Digital Mirrorless (3:2)", ["digital"],
        "Fujifilm X-Mount", x_lenses, [C_DIG, C_STREET], "standard", "r3x2", "fujifilm_classic",
        FUJI_GEN5_NO_REALA, "jp_everyday_balanced", "slrMirrorless",
        "Crisp, balanced colour with classic tactile top dials for still photography.",
        "Landscapes, documentary reportage and all-around shooting.", fref,
        rendering={"sharpness": 8, "clarity": 6, "grainScale": 0.85},
    ))
    items.append(cam(
        "fuji_xpro3", "fujifilm", "Fujifilm X-Pro3", "X-Pro3", 2019, "Hybrid-Finder Mirrorless", "digital", "Digital Rangefinder (3:2)", ["digital"],
        "Fujifilm X-Mount", x_lenses, [C_STREET, C_RF, C_DIG], "rangefinder", "r3x2", "fujifilm_date",
        FUJI_GEN4, "jp_nostalgia_negative", "classicRangefinder",
        "Deliberate, film-first shooting with hidden LCD and Classic Neg character.",
        "Unfiltered street photography and personal photo essays.", fref,
        rendering={"contrast": 0.06, "shadowTone": -0.05, "grainScale": 1.15},
    ))
    items.append(cam(
        "fuji_xs20", "fujifilm", "Fujifilm X-S20", "X-S20", 2023, "APS-C Digital Hybrid", "digital", "Digital Mirrorless (3:2)", ["digital"],
        "Fujifilm X-Mount", x_lenses, [C_DIG], "standard", "r3x2", "fujifilm_classic",
        FUJI_GEN5_NO_REALA, "jp_amber_nostalgia", "slrMirrorless",
        "Clean, approachable colour with lively modern warmth.",
        "Everyday portraits, travel diaries and family moments.", fref,
        rendering={"saturation": 0.04, "grainScale": 0.80},
    ))
    items.append(cam(
        "fuji_gfx100ii", "fujifilm", "Fujifilm GFX 100 II", "GFX 100 II", 2023, "Digital Medium-Format", "digital",
        "Digital Medium-Format Style (4:3)", ["digital"], "Fujifilm G-Mount", gfx_lenses,
        [C_MF, C_DIG, C_FASHION], "mediumFormat", "r4x3", "fujifilm_classic",
        FUJI_GEN5, "jp_reala_ace", "mediumFormatModern",
        "Refined tonal gradation, Reala Ace colour and effortless medium-format depth.",
        "Editorial portraits, architecture and fine-art landscapes.", fref,
        rendering={"highlightSoftness": 14, "clarity": 8, "grainScale": 0.65},
    ))
    items.append(cam(
        "fuji_gfx100sii", "fujifilm", "Fujifilm GFX 100S II", "GFX 100S II", 2024, "Digital Medium-Format", "digital",
        "Digital Medium-Format Style (4:3)", ["digital"], "Fujifilm G-Mount", gfx_lenses,
        [C_MF, C_DIG], "mediumFormat", "r4x3", "fujifilm_classic",
        FUJI_GEN5, "jp_amber_nostalgia", "mediumFormatModern",
        "Smooth highlight roll-off and rich, understated medium-format colour.",
        "Travel portraiture, quiet landscapes and studio studies.", fref,
        rendering={"highlightSoftness": 12, "saturation": -0.02, "grainScale": 0.70},
    ))
    # 24 additional Fujifilm film & digital models
    for fid, name, short, yr, ctype, cat, fmt_l, fmts, mount, lenses, cols, exp, asp, frame, films, def_f, sil, fixed, desc, best, rend in [
        ("fuji_st801", "Fujica ST801", "ST801", 1972, "Mechanical 35mm SLR", "analogue", "35mm Film (36×24mm)", ["135"], "M42 Screw Mount", ["EBC Fujinon 50mm f/1.4", "EBC Fujinon 28mm f/3.5"], [C_JP, C_SLR], "standard", "r3x2", "contact_film", FILM_135, "an_verde_400", "slrMirrorless", False, "Classic 1970s Fujica SLR with 1/2000s shutter and crisp EBC Fujinon glass.", "Everyday 35mm film and travel reportage.", {"highlightSoftness": 10}),
        ("fuji_klasse", "Fujifilm Klasse", "Klasse", 2001, "Luxury 35mm Compact", "analogue", "35mm Film (36×24mm)", ["135"], "Fixed Super-EBC Fujinon 38mm f/2.6", ["Fixed Super-EBC Fujinon 38mm f/2.6"], [C_JP, C_PNS], "pointAndShoot", "r3x2", "fujifilm_date", FILM_135, "an_pro_400h", "pointAndShoot", True, "Cult Japanese luxury 38mm compact with whisper-clean EBC rendering.", "Daily street snapshots, cafés and travel albums.", {"highlightSoftness": 10}),
        ("fuji_klasse_w", "Fujifilm Klasse W", "Klasse W", 2006, "Wide-Angle 35mm Compact", "analogue", "35mm Film (36×24mm)", ["135"], "Fixed Super-EBC Fujinon 28mm f/2.8", ["Fixed Super-EBC Fujinon 28mm f/2.8"], [C_JP, C_PNS, C_STREET], "pointAndShoot", "r3x2", "fujifilm_date", FILM_135, "an_verde_400", "pointAndShoot", True, "Wide 28mm luxury Japanese point-and-shoot famed for street candids.", "Street photography, interiors and travel diaries.", {"contrast": 0.03, "highlightSoftness": 8}),
        ("fuji_natura_classica", "Fujifilm Natura Classica", "Natura", 2006, "Low-Light 35mm Compact", "analogue", "35mm Film (36×24mm)", ["135"], "Fixed Super-EBC 28-56mm f/2.8-5.4", ["Fixed Super-EBC 28-56mm"], [C_JP, C_PNS], "pointAndShoot", "r3x2", "fujifilm_date", FILM_135, "an_portrait_800", "pointAndShoot", True, "Designed around high-speed film for warm, flash-free ambient night memories.", "Indoors, cafés, dusk and nostalgic family scenes.", {"temperature": 5, "highlightSoftness": 12}),
        ("fuji_natura_black", "Fujifilm Natura Black F1.9", "Natura F1.9", 2004, "Fast-Lens 35mm Compact", "analogue", "35mm Film (36×24mm)", ["135"], "Fixed Super-EBC Fujinon 24mm f/1.9", ["Fixed Super-EBC 24mm f/1.9"], [C_JP, C_PNS, C_STREET], "pointAndShoot", "r3x2", "fujifilm_date", FILM_135, "an_portrait_800", "pointAndShoot", True, "Rare ultra-bright 24mm f/1.9 compact built for natural-light night film.", "Night street scenes and intimate indoor documentary.", {"temperature": 4, "highlightSoftness": 10}),
        ("fuji_ga645", "Fujifilm GA645", "GA645", 1995, "Autofocus 645 Point-and-Shoot", "analogue", "120 Medium Format (6×4.5)", ["120"], "Fixed Super-EBC Fujinon 60mm f/4", ["Fixed Super-EBC Fujinon 60mm f/4"], [C_JP, C_MF, C_PNS], "mediumFormat", "r6x45", "medium_format_white", FILM_120, "an_pro_400h", "pointAndShoot", True, "Effortless portrait-oriented autofocus 645 medium-format compact.", "Travel portraiture and casual medium-format street work.", {"highlightSoftness": 12, "grainScale": 0.85}),
        ("fuji_ga645zi", "Fujifilm GA645Zi", "GA645Zi", 1998, "Zoom 645 Medium-Format", "analogue", "120 Medium Format (6×4.5)", ["120"], "Fixed Super-EBC 55-90mm f/4.5-6.9", ["Fixed Super-EBC 55-90mm"], [C_JP, C_MF], "mediumFormat", "r6x45", "medium_format_white", FILM_120, "an_portrait_400", "pointAndShoot", True, "Titanium-bodied zoom 645 compact for effortless medium-format travel.", "Travel portraits and documentary reportage.", {"highlightSoftness": 10, "grainScale": 0.85}),
        ("fuji_gs645s", "Fujifilm GS645S", "GS645S", 1984, "Wide 645 Rangefinder", "analogue", "120 Medium Format (6×4.5)", ["120"], "Fixed EBC Fujinon-W 60mm f/4", ["Fixed EBC Fujinon-W 60mm f/4"], [C_JP, C_MF, C_RF], "rangefinder", "r6x45", "medium_format_white", FILM_120, "an_vivid_100", "classicRangefinder", True, "Lightweight 645 rangefinder with iconic lens-guard roll bar.", "Hiking, travel landscapes and street medium format.", {"clarity": 6, "grainScale": 0.85}),
        ("fuji_gw690iii", "Fujifilm GW690 III", "GW690 III", 1992, "6×9 Medium-Format Rangefinder", "analogue", "120 Medium Format (6×9)", ["120"], "Fixed EBC Fujinon 90mm f/3.5", ["Fixed EBC Fujinon 90mm f/3.5"], [C_ICONS, C_JP, C_MF, C_RF], "rangefinder", "r6x9", "medium_format_white", FILM_120, "an_vivid_100", "classicRangefinder", True, "The legendary 'Texas Leica' — massive 6×9 negatives with crisp 90mm optics.", "Grand landscapes, architecture and rich colour travel.", {"clarity": 8, "highlightSoftness": 10, "grainScale": 0.72}),
        ("fuji_gsw690iii", "Fujifilm GSW690 III", "GSW690 III", 1992, "Wide 6×9 Rangefinder", "analogue", "120 Medium Format (6×9)", ["120"], "Fixed EBC Fujinon-SW 65mm f/5.6", ["Fixed EBC Fujinon-SW 65mm f/5.6"], [C_JP, C_MF, C_RF], "rangefinder", "r6x9", "medium_format_white", FILM_120, "an_vivid_100", "classicRangefinder", True, "Wide-angle 65mm sibling of the GW690 III for sweeping 6×9 vistas.", "Architecture, wide landscapes and environmental portraits.", {"clarity": 8, "grainScale": 0.72}),
        ("fuji_gf670", "Fujifilm GF670", "GF670", 2009, "Folding 6×6 / 6×7 Rangefinder", "analogue", "120 Medium Format (6×7 / 6×6)", ["120"], "Fixed EBC Fujinon 80mm f/3.5", ["Fixed EBC Fujinon 80mm f/3.5"], [C_JP, C_MF, C_RF], "rangefinder", "r6x7", "medium_format_white", FILM_120, "an_portrait_400", "classicRangefinder", True, "Pocketable folding bellows rangefinder switching between 6×7 and 6×6.", "Travel medium format, quiet landscapes and portraits.", {"highlightSoftness": 12, "grainScale": 0.78}),
        ("fuji_tx1", "Fujifilm TX-1", "TX-1", 1998, "Panoramic 35mm Rangefinder", "analogue", "35mm Panoramic (65×24mm)", ["135"], "Fujifilm TX / XPan", xpan_lenses, [C_JP, C_PANO, C_RF], "panoramic", "r65x24", "hasselblad_xpan", FILM_135, "an_tungsten_800", "panoramic", False, "Japanese-market twin of the Hasselblad XPan in warm champagne titanium.", "Cinematic panoramas, neon nights and travel essays.", {"contrast": 0.04, "highlightSoftness": 8}),
        ("fuji_tx2", "Fujifilm TX-2", "TX-2", 2003, "Panoramic 35mm Rangefinder", "analogue", "35mm Panoramic (65×24mm)", ["135"], "Fujifilm TX / XPan", xpan_lenses, [C_JP, C_PANO, C_RF], "panoramic", "r65x24", "hasselblad_xpan", FILM_135, "an_portrait_400", "panoramic", False, "Updated champagne TX-2 panoramic rangefinder with in-finder metering.", "Wide cinematic street photography and landscapes.", {"contrast": 0.03, "highlightSoftness": 10}),
        ("fuji_x100", "Fujifilm X100", "X100", 2011, "Fixed-Lens Digital Compact", "digital", "Digital Compact (3:2)", ["digital"], "Fixed Fujinon 23mm f/2", ["Fixed Fujinon 23mm f/2"], [C_JP, C_STREET, C_DIG], "rangefinder", "r3x2", "fujifilm_classic", FUJI_GEN1, "jp_everyday_balanced", "compactRangefinder", True, "The 2011 hybrid-viewfinder original that sparked modern retro compacts.", "Soft, luminous everyday travel and street candids.", {"highlightSoftness": 12, "temperature": 3}),
        ("fuji_x100s", "Fujifilm X100S", "X100S", 2013, "Fixed-Lens Digital Compact", "digital", "Digital Compact (3:2)", ["digital"], "Fixed Fujinon 23mm f/2", ["Fixed Fujinon 23mm f/2"], [C_STREET, C_DIG], "rangefinder", "r3x2", "fujifilm_classic", FUJI_GEN1, "jp_soft_portrait", "compactRangefinder", True, "First X-Trans II X100 with gentle highlight roll-off and organic colour.", "Everyday portraits, travel and soft daylight scenes.", {"highlightSoftness": 10}),
        ("fuji_x100t", "Fujifilm X100T", "X100T", 2014, "Fixed-Lens Digital Compact", "digital", "Digital Compact (3:2)", ["digital"], "Fixed Fujinon 23mm f/2", ["Fixed Fujinon 23mm f/2"], [C_STREET, C_DIG], "rangefinder", "r3x2", "fujifilm_classic", FUJI_GEN3, "jp_documentary_chrome", "compactRangefinder", True, "Brought Classic Chrome to the X100 line with electronic rangefinder assist.", "Muted documentary street photography.", {"contrast": 0.02, "highlightSoftness": 10}),
        ("fuji_x100f", "Fujifilm X100F", "X100F", 2017, "Fixed-Lens Digital Compact", "digital", "Digital Compact (3:2)", ["digital"], "Fixed Fujinon 23mm f/2", ["Fixed Fujinon 23mm f/2"], [C_STREET, C_DIG], "rangefinder", "r3x2", "fujifilm_classic", FUJI_GEN3, "jp_expressive_mono", "compactRangefinder", True, "X-Trans III compact adding Acros monochrome and classic ISO dial.", "Street B&W, travel and spontaneous everyday frames.", {"clarity": 4, "grainScale": 0.95}),
        ("fuji_xpro1", "Fujifilm X-Pro1", "X-Pro1", 2012, "Hybrid-Finder Mirrorless", "digital", "Digital Rangefinder (3:2)", ["digital"], "Fujifilm X-Mount", x_lenses, [C_RF, C_STREET, C_DIG], "rangefinder", "r3x2", "fujifilm_classic", FUJI_GEN1, "jp_everyday_balanced", "classicRangefinder", False, "Original X-Trans I body cherished for its organic, film-like colour response.", "Unrushed street photography and atmospheric travel.", {"temperature": 3, "highlightSoftness": 12}),
        ("fuji_xpro2", "Fujifilm X-Pro2", "X-Pro2", 2016, "Hybrid-Finder Mirrorless", "digital", "Digital Rangefinder (3:2)", ["digital"], "Fujifilm X-Mount", x_lenses, [C_ICONS, C_RF, C_STREET, C_DIG], "rangefinder", "r3x2", "fujifilm_classic", FUJI_GEN3, "jp_expressive_mono", "classicRangefinder", False, "Weather-sealed hybrid-finder workhorse that debuted Acros monochrome.", "Documentary reportage, street B&W and rain-soaked cities.", {"contrast": 0.04, "clarity": 6}),
        ("fuji_xt1", "Fujifilm X-T1", "X-T1", 2014, "APS-C Digital Mirrorless", "digital", "Digital Mirrorless (3:2)", ["digital"], "Fujifilm X-Mount", x_lenses, [C_DIG], "standard", "r3x2", "fujifilm_classic", FUJI_GEN3, "jp_documentary_chrome", "slrMirrorless", False, "SLR-styled weather-sealed X-Trans II classic with tactile exposure dials.", "Travel, landscapes and documentary stills.", {"highlightSoftness": 10}),
        ("fuji_xt3", "Fujifilm X-T3", "X-T3", 2018, "APS-C Digital Mirrorless", "digital", "Digital Mirrorless (3:2)", ["digital"], "Fujifilm X-Mount", x_lenses, [C_DIG], "standard", "r3x2", "fujifilm_classic", FUJI_GEN4, "jp_cinema_soft", "slrMirrorless", False, "Fast X-Trans IV all-rounder introducing Eterna cinema rendering.", "Cinematic stills, street and documentary work.", {"clarity": 4}),
        ("fuji_xe4", "Fujifilm X-E4", "X-E4", 2021, "Minimalist Rangefinder-Style", "digital", "Digital Mirrorless (3:2)", ["digital"], "Fujifilm X-Mount", ["XF 27mm f/2.8 R WR", "XF 35mm f/2 R WR"], [C_STREET, C_DIG], "rangefinder", "r3x2", "fujifilm_classic", FUJI_GEN4, "jp_nostalgia_negative", "compactRangefinder", False, "Ultra-clean flat-bodied pocketable X-mount camera for pancake lenses.", "Minimalist everyday carry and street photography.", {"contrast": 0.02, "grainScale": 0.95}),
        ("fuji_gfx50r", "Fujifilm GFX 50R", "GFX 50R", 2018, "Rangefinder-Style Medium Format", "digital", "Digital Medium-Format Style (4:3)", ["digital"], "Fujifilm G-Mount", gfx_lenses, [C_MF, C_STREET, C_DIG], "mediumFormat", "r4x3", "fujifilm_classic", FUJI_GEN3, "jp_documentary_chrome", "mediumFormatModern", False, "Flat rangefinder-inspired digital medium format beloved for tonal richness.", "Environmental portraiture, travel and quiet street scenes.", {"highlightSoftness": 14, "grainScale": 0.72}),
        ("fuji_gfx50sii", "Fujifilm GFX 50S II", "GFX 50S II", 2021, "Digital Medium-Format", "digital", "Digital Medium-Format Style (4:3)", ["digital"], "Fujifilm G-Mount", gfx_lenses, [C_MF, C_DIG], "mediumFormat", "r4x3", "fujifilm_classic", FUJI_GEN5_NO_REALA, "jp_amber_nostalgia", "mediumFormatModern", False, "Stabilised digital medium format introducing Nostalgic Negative warmth.", "Portraits, landscapes and golden-hour editorials.", {"highlightSoftness": 14, "temperature": 2, "grainScale": 0.70}),
    ]:
        items.append(cam(
            fid, "fujifilm", name, short, yr, ctype, cat, fmt_l, fmts, mount, lenses, cols,
            exp, asp, frame, films, def_f, sil, desc, best, fref, fixed=fixed, rendering=rend,
        ))

    # =========================================================================
    # D. MAMIYA (12 models — C220/C330 TLR, RB67, RZ67, 645, Mamiya 6/7)
    # =========================================================================
    rz_lenses = ["Mamiya-Sekor Z 110mm f/2.8W", "Mamiya-Sekor Z 65mm f/4W", "Mamiya-Sekor Z 180mm f/4.5W-N"]
    rb_lenses = ["Mamiya-Sekor C 90mm f/3.8", "Mamiya-Sekor C 127mm f/3.8", "Mamiya-Sekor C 65mm f/4.5"]
    m645_lenses = ["Mamiya-Sekor C 80mm f/1.9", "Mamiya-Sekor C 80mm f/2.8", "Mamiya-Sekor C 45mm f/2.8"]
    m7_lenses = ["Mamiya 80mm f/4L", "Mamiya 65mm f/4L", "Mamiya 43mm f/4.5L"]
    tlr_lenses = ["Mamiya-Sekor 80mm f/2.8", "Mamiya-Sekor 55mm f/4.5", "Mamiya-Sekor 135mm f/4.5"]
    mref = "https://camerapedia.fandom.com/wiki/Mamiya"

    for mid, name, short, yr, ctype, fmt_l, mount, lenses, cols, exp, asp, def_f, sil, desc, best, rend in [
        ("mamiya_rz67_proii", "Mamiya RZ67 Pro II", "RZ67 Pro II", 1993, "6×7 Studio Bellows SLR", "120 Medium Format (6×7)", "Mamiya RZ", rz_lenses, [C_ICONS, C_MF, C_FASHION, C_JP], "mediumFormat", "r6x7", "an_portrait_160", "mediumFormatCube", "The gold standard of 1990s fashion studios with rotating 6×7 back and 110mm f/2.8.", "Fashion editorials, studio portraits and fine-art colour.", {"highlightSoftness": 16, "grainScale": 0.76}),
        ("mamiya_rz67", "Mamiya RZ67 Professional", "RZ67", 1982, "6×7 Studio Bellows SLR", "120 Medium Format (6×7)", "Mamiya RZ", rz_lenses, [C_MF, C_FASHION, C_JP], "mediumFormat", "r6x7", "an_portrait_400", "mediumFormatCube", "Electronic bellows 6×7 SLR with effortless rotating portrait/landscape back.", "Editorial portraiture and studio still life.", {"highlightSoftness": 15, "grainScale": 0.78}),
        ("mamiya_rb67_pros", "Mamiya RB67 Pro S", "RB67 Pro S", 1974, "Mechanical 6×7 SLR", "120 Medium Format (6×7)", "Mamiya RB", rb_lenses, [C_MF, C_FASHION, C_JP], "mediumFormat", "r6x7", "an_portrait_400", "mediumFormatCube", "Tank-like fully mechanical rotating-back 6×7 studio classic.", "Portrait sessions, studio work and deliberate landscapes.", {"highlightSoftness": 14, "grainScale": 0.80}),
        ("mamiya_rb67_prosd", "Mamiya RB67 Pro SD", "RB67 Pro SD", 1990, "Mechanical 6×7 SLR", "120 Medium Format (6×7)", "Mamiya RB (KL)", rb_lenses, [C_MF, C_FASHION, C_JP], "mediumFormat", "r6x7", "an_portrait_160", "mediumFormatCube", "Final mechanical RB67 with enlarged mount for ultra-sharp KL lenses.", "Studio fashion and crisp medium-format portraits.", {"highlightSoftness": 14, "clarity": 4, "grainScale": 0.78}),
        ("mamiya_7ii", "Mamiya 7 II", "Mamiya 7 II", 1999, "6×7 Film Rangefinder", "120 Medium Format (6×7)", "Mamiya 7", m7_lenses, [C_ICONS, C_MF, C_RF, C_JP], "rangefinder", "r6x7", "an_portrait_400", "classicRangefinder", "Featherweight 6×7 rangefinder with some of the sharpest medium-format lenses ever made.", "Travel landscapes, architecture and environmental portraits.", {"clarity": 10, "sharpness": 8, "grainScale": 0.72}),
        ("mamiya_7", "Mamiya 7", "Mamiya 7", 1995, "6×7 Film Rangefinder", "120 Medium Format (6×7)", "Mamiya 7", m7_lenses, [C_MF, C_RF, C_JP], "rangefinder", "r6x7", "an_vivid_100", "classicRangefinder", "Handheld 6×7 rangefinder bringing large-negative clarity to the field.", "Landscapes, documentary colour and quiet travel.", {"clarity": 9, "sharpness": 8, "grainScale": 0.74}),
        ("mamiya_6", "Mamiya 6", "Mamiya 6", 1989, "Collapsible 6×6 Rangefinder", "120 Medium Format (6×6)", "Mamiya 6", ["Mamiya G 75mm f/3.5", "Mamiya G 50mm f/4", "Mamiya G 150mm f/4.5"], [C_MF, C_RF, C_JP], "rangefinder", "r1x1", "an_portrait_400", "classicRangefinder", "Collapsible 6×6 rangefinder famed for whisper-quiet leaf shutters on the street.", "Square travel documentary and street portraits.", {"clarity": 8, "grainScale": 0.78}),
        ("mamiya_645", "Mamiya 645", "M645", 1975, "6×4.5 Medium-Format SLR", "120 Medium Format (6×4.5)", "Mamiya 645", m645_lenses, [C_MF, C_JP], "mediumFormat", "r6x45", "an_portrait_400", "mediumFormatCube", "Compact SLR-handled 645 that brought medium format to everyday shooting.", "Portraits, weddings and handheld 120 photography.", {"highlightSoftness": 12, "grainScale": 0.85}),
        ("mamiya_645_pro", "Mamiya 645 Pro", "645 Pro", 1992, "Modular 6×4.5 SLR", "120 Medium Format (6×4.5)", "Mamiya 645", m645_lenses, [C_MF, C_FASHION, C_JP], "mediumFormat", "r6x45", "an_pro_400h", "mediumFormatCube", "Modular 645 system with interchangeable backs and fast 80mm f/1.9 optics.", "Editorial portraits and natural-light fashion.", {"highlightSoftness": 12, "grainScale": 0.82}),
        ("mamiya_645_afd", "Mamiya 645 AFD", "645 AFD", 2001, "Autofocus 6×4.5 SLR", "120 Medium Format (6×4.5)", "Mamiya 645 AF", ["Mamiya AF 80mm f/2.8", "Mamiya AF 55mm f/2.8", "Mamiya AF 150mm f/3.5"], [C_MF, C_FASHION, C_JP], "mediumFormat", "r6x45", "an_portrait_160", "mediumFormatModern", "Autofocus 645 workhorse built for rapid studio and digital-back transition.", "Commercial fashion and editorial portraiture.", {"clarity": 6, "grainScale": 0.80}),
        ("mamiya_c220", "Mamiya C220", "C220", 1968, "Interchangeable-Lens TLR", "120 Medium Format (6×6)", "Mamiya TLR", tlr_lenses, [C_MF, C_JP], "mediumFormat", "r1x1", "an_mono_400", "tlr", "Lightweight bellows twin-lens reflex with close-focusing interchangeable lenses.", "Square portraits, close-ups and classic monochrome.", {"highlightSoftness": 12, "grainScale": 0.88}),
        ("mamiya_c330", "Mamiya C330", "C330", 1969, "Professional TLR", "120 Medium Format (6×6)", "Mamiya TLR", tlr_lenses, [C_MF, C_JP], "mediumFormat", "r1x1", "an_portrait_400", "tlr", "Flagship interchangeable-lens TLR with automatic parallax compensation.", "Studio square portraits and deliberate street craft.", {"highlightSoftness": 12, "grainScale": 0.86}),
    ]:
        items.append(cam(
            mid, "mamiya", name, short, yr, ctype, "analogue", fmt_l, ["120"],
            mount, lenses, cols, exp, asp, "medium_format_white",
            FILM_120, def_f, sil, desc, best, mref, rendering=rend,
        ))

    # =========================================================================
    # E. PENTAX (11 models — Spotmatic, K1000, LX, MX, 6x7/67/67II, 645/N/Z, 17)
    # =========================================================================
    k_lenses = ["SMC Pentax 50mm f/1.4", "SMC Pentax 28mm f/2.8", "SMC Pentax-M 40mm f/2.8"]
    p67_lenses = ["SMC Takumar 105mm f/2.4", "SMC Pentax 67 55mm f/4", "SMC Pentax 67 90mm f/2.8"]
    p645_lenses = ["SMC Pentax-A 645 75mm f/2.8", "SMC Pentax-FA 645 45mm f/2.8", "SMC Pentax-FA 645 150mm f/2.8"]
    pref = "https://www.ricoh-imaging.co.jp/english/products/"

    for pid, name, short, yr, ctype, cat, fmt_l, fmts, mount, lenses, cols, exp, asp, frame, films, def_f, sil, fixed, desc, best, rend in [
        ("pentax_spotmatic", "Asahi Pentax Spotmatic", "Spotmatic", 1964, "35mm Mechanical SLR", "analogue", "35mm Film (36×24mm)", ["135"], "M42 Screw Mount", ["Super-Takumar 50mm f/1.4", "Super-Takumar 35mm f/3.5", "Super-Takumar 55mm f/1.8"], [C_SLR, C_JP], "standard", "r3x2", "contact_film", FILM_135, "an_golden_200", "slrMirrorless", False, "Landmark 1964 TTL-metered SLR paired with warm, glowing Takumar glass.", "Warm vintage portraits and 1960s/70s colour documentary.", {"temperature": 5, "highlightSoftness": 12}),
        ("pentax_k1000", "Pentax K1000", "K1000", 1976, "35mm Student/Classic SLR", "analogue", "35mm Film (36×24mm)", ["135"], "Pentax K", k_lenses, [C_ICONS, C_SLR, C_JP], "standard", "r3x2", "contact_film", FILM_135, "an_mono_400", "slrMirrorless", False, "Simple, indestructible all-manual SLR that taught generations photography.", "Learning film, everyday monochrome and candid 35mm.", {"highlightSoftness": 10}),
        ("pentax_lx", "Pentax LX", "LX", 1980, "Professional 35mm SLR", "analogue", "35mm Film (36×24mm)", ["135"], "Pentax K", k_lenses, [C_SLR, C_JP], "standard", "r3x2", "leica_minimal", FILM_135, "an_portrait_400", "slrMirrorless", False, "Weather-sealed flagship Pentax SLR with interchangeable viewfinders and off-the-film metering.", "All-weather documentary, night photography and reportage.", {"clarity": 5, "highlightSoftness": 10}),
        ("pentax_mx", "Pentax MX", "MX", 1976, "Compact Mechanical SLR", "analogue", "35mm Film (36×24mm)", ["135"], "Pentax K", k_lenses, [C_SLR, C_STREET, C_JP], "standard", "r3x2", "contact_film", FILM_135, "an_trix_400", "slrMirrorless", False, "Tiny all-mechanical SLR with one of the brightest viewfinders in 35mm.", "Travel street work and pocketable SLR shooting.", {"contrast": 0.03, "highlightSoftness": 10}),
        ("pentax_6x7", "Pentax 6×7", "6×7", 1969, "6×7 Medium-Format SLR", "analogue", "120 Medium Format (6×7)", ["120"], "Pentax 67", p67_lenses, [C_MF, C_FASHION, C_JP], "mediumFormat", "r6x7", "medium_format_white", FILM_120, "an_portrait_400", "slrMirrorless", False, "Original giant-SLR 6×7 camera introducing the iconic 105mm f/2.4 Takumar.", "Dreamy shallow-depth portraits and environmental fashion.", {"highlightSoftness": 15, "grainScale": 0.78}),
        ("pentax_67", "Pentax 67", "Pentax 67", 1989, "6×7 Medium-Format SLR", "analogue", "120 Medium Format (6×7)", ["120"], "Pentax 67", p67_lenses, [C_ICONS, C_MF, C_FASHION, C_JP], "mediumFormat", "r6x7", "medium_format_white", FILM_120, "an_portrait_400", "slrMirrorless", False, "Iconic handheld 6×7 SLR beloved for creamy 105mm f/2.4 portrait rendering.", "Classic editorial portraits, landscapes and travel.", {"highlightSoftness": 15, "grainScale": 0.78}),
        ("pentax_67ii", "Pentax 67 II", "67 II", 1998, "Electronic 6×7 SLR", "analogue", "120 Medium Format (6×7)", ["120"], "Pentax 67", p67_lenses, [C_MF, C_FASHION, C_JP], "mediumFormat", "r6x7", "medium_format_white", FILM_120, "an_portrait_160", "slrMirrorless", False, "Refined aperture-priority 6×7 with ergonomic grip and bright AE prism.", "Location portraits, fashion and fine-art landscapes.", {"highlightSoftness": 14, "clarity": 4, "grainScale": 0.76}),
        ("pentax_645", "Pentax 645", "645", 1984, "Motorised 6×4.5 SLR", "analogue", "120 Medium Format (6×4.5)", ["120"], "Pentax 645", p645_lenses, [C_MF, C_JP], "mediumFormat", "r6x45", "medium_format_white", FILM_120, "an_pro_400h", "mediumFormatModern", False, "Fast handheld 645 field camera with built-in motor drive.", "Field landscapes, weddings and reportage.", {"highlightSoftness": 12, "grainScale": 0.84}),
        ("pentax_645n", "Pentax 645N", "645N", 1997, "Autofocus 6×4.5 SLR", "analogue", "120 Medium Format (6×4.5)", ["120"], "Pentax 645 FA", p645_lenses, [C_MF, C_JP], "mediumFormat", "r6x45", "medium_format_white", FILM_120, "an_portrait_400", "mediumFormatModern", False, "Responsive autofocus 645 with data imprinting along the film edge.", "Weddings, travel portraits and fast medium format.", {"highlightSoftness": 12, "grainScale": 0.82}),
        ("pentax_645z", "Pentax 645Z", "645Z", 2014, "Digital Medium-Format DSLR", "digital", "Digital Medium-Format Style (4:3)", ["digital"], "Pentax 645 FA/D-FA", p645_lenses, [C_MF, C_DIG], "mediumFormat", "r4x3", "medium_format_white", DIG_CLASSIC, "nd_landscape", "mediumFormatModern", False, "Weather-sealed digital medium-format DSLR prized for rich landscape colour.", "Landscapes, architecture and rugged outdoor studio work.", {"clarity": 8, "grainScale": 0.65}),
        ("pentax_17", "Pentax 17", "Pentax 17", 2024, "35mm Half-Frame Compact", "analogue", "35mm Half-Frame (24×18mm)", ["135"], "Fixed HD Pentax 25mm f/3.5", ["Fixed HD Pentax 25mm f/3.5 (37mm eq.)"], [C_ICONS, C_PNS, C_JP], "halfFrame", "rHalfFrame", "half_frame_border", FILM_135, "an_golden_200", "halfFrame", True, "Modern vertical half-frame 35mm camera doubling every roll to 72 portrait frames.", "Vertical travel diaries, diptychs and everyday film notes.", {"temperature": 3, "highlightSoftness": 10, "grainScale": 1.15}),
    ]:
        items.append(cam(
            pid, "pentax", name, short, yr, ctype, cat, fmt_l, fmts, mount, lenses, cols,
            exp, asp, frame, films, def_f, sil, desc, best, pref, fixed=fixed, rendering=rend,
        ))

    # =========================================================================
    # F. CONTAX & YASHICA (12 models)
    # =========================================================================
    g_lenses = ["Carl Zeiss Planar 45mm f/2 G", "Carl Zeiss Biogon 28mm f/2.8 G", "Carl Zeiss Sonnar 90mm f/2.8 G"]
    cy_lenses = ["Carl Zeiss Planar 50mm f/1.4 C/Y", "Carl Zeiss Distagon 28mm f/2.8 C/Y", "Carl Zeiss Sonnar 85mm f/2.8 C/Y"]
    c645_lenses = ["Carl Zeiss Planar 80mm f/2", "Carl Zeiss Distagon 45mm f/2.8", "Carl Zeiss Sonnar 140mm f/2.8"]
    cref = "https://camerapedia.fandom.com/wiki/Contax"

    for cid, mfg, name, short, yr, ctype, fmt_l, fmts, mount, lenses, cols, exp, asp, frame, films, def_f, sil, fixed, desc, best, rend in [
        ("contax_t", "contax", "Contax T", "Contax T", 1984, "Folding 35mm Rangefinder", "35mm Film (36×24mm)", ["135"], "Fixed Carl Zeiss Sonnar 38mm f/2.8", ["Fixed Zeiss Sonnar 38mm f/2.8 T*"], [C_PNS, C_RF], "pointAndShoot", "r3x2", "fujifilm_date", FILM_135, "an_golden_200", "pointAndShoot", True, "Titanium folding pocket rangefinder with jewel-like 38mm Sonnar optics.", "Discreet street snapshots and warm travel memories.", {"contrast": 0.04, "temperature": 3}),
        ("contax_t2", "contax", "Contax T2", "Contax T2", 1990, "Luxury 35mm Point-and-Shoot", "35mm Film (36×24mm)", ["135"], "Fixed Carl Zeiss Sonnar 38mm f/2.8", ["Fixed Zeiss Sonnar 38mm f/2.8 T*"], [C_ICONS, C_PNS, C_STREET], "pointAndShoot", "r3x2", "fujifilm_date", FILM_135, "an_golden_200", "pointAndShoot", True, "Iconic champagne-titanium compact celebrated for crisp Sonnar colour and flash.", "Candid portraits, nights out and nostalgic everyday rolls.", {"contrast": 0.04, "temperature": 4, "highlightSoftness": 8}),
        ("contax_t3", "contax", "Contax T3", "Contax T3", 2001, "Luxury 35mm Point-and-Shoot", "35mm Film (36×24mm)", ["135"], "Fixed Carl Zeiss Sonnar 35mm f/2.8", ["Fixed Zeiss Sonnar 35mm f/2.8 T*"], [C_ICONS, C_PNS, C_STREET], "pointAndShoot", "r3x2", "fujifilm_date", FILM_135, "an_portrait_400", "pointAndShoot", True, "Ultra-compact 35mm Sonnar luxury point-and-shoot with razor-sharp contrast.", "Editorial candids, travel and effortless street rolls.", {"contrast": 0.05, "clarity": 6}),
        ("contax_g1", "contax", "Contax G1", "Contax G1", 1994, "Autofocus 35mm Rangefinder", "35mm Film (36×24mm)", ["135"], "Contax G", g_lenses, [C_RF, C_STREET], "rangefinder", "r3x2", "leica_minimal", FILM_135, "an_portrait_400", "classicRangefinder", False, "Titanium autofocus rangefinder pairing modern speed with Carl Zeiss G glass.", "Travel, candid portraiture and crisp documentary.", {"clarity": 6, "contrast": 0.04}),
        ("contax_g2", "contax", "Contax G2", "Contax G2", 1996, "Autofocus 35mm Rangefinder", "35mm Film (36×24mm)", ["135"], "Contax G", g_lenses, [C_ICONS, C_RF, C_STREET, C_FASHION], "rangefinder", "r3x2", "leica_minimal", FILM_135, "an_portrait_400", "classicRangefinder", False, "Fast, precise autofocus Zeiss rangefinder beloved in editorial & street photography.", "Fast candid fashion, travel and vibrant street scenes.", {"clarity": 8, "contrast": 0.05}),
        ("contax_rts", "contax", "Contax RTS", "RTS", 1975, "Porsche-Designed 35mm SLR", "35mm Film (36×24mm)", ["135"], "Contax/Yashica (C/Y)", cy_lenses, [C_SLR], "standard", "r3x2", "leica_minimal", FILM_135, "an_portrait_400", "slrMirrorless", False, "Porsche-styled electronic SLR with feather-touch shutter and Zeiss C/Y optics.", "Portraits, architecture and classic 35mm colour.", {"contrast": 0.04, "highlightSoftness": 8}),
        ("contax_rts_iii", "contax", "Contax RTS III", "RTS III", 1990, "Vacuum-Back Pro 35mm SLR", "35mm Film (36×24mm)", ["135"], "Contax/Yashica (C/Y)", cy_lenses, [C_SLR, C_FASHION], "standard", "r3x2", "leica_minimal", FILM_135, "an_vivid_100", "slrMirrorless", False, "Ceramic vacuum pressure-plate flagship keeping 35mm film optically flat.", "Studio 35mm, fashion and ultra-sharp Zeiss work.", {"clarity": 8, "contrast": 0.05}),
        ("contax_645", "contax", "Contax 645", "Contax 645", 1999, "Autofocus 6×4.5 SLR", "120 Medium Format (6×4.5)", ["120"], "Contax 645", c645_lenses, [C_ICONS, C_MF, C_FASHION], "mediumFormat", "r6x45", "medium_format_white", FILM_120, "an_portrait_400", "mediumFormatModern", False, "Iconic romantic-portrait 645 built around the luminous Planar 80mm f/2.", "Fine-art weddings, romantic portraits and editorial fashion.", {"highlightSoftness": 16, "temperature": 3, "grainScale": 0.80}),
        ("yashica_t4", "yashica", "Yashica T4", "Yashica T4", 1992, "35mm Point-and-Shoot", "35mm Film (36×24mm)", ["135"], "Fixed Carl Zeiss Tessar 35mm f/3.5", ["Fixed Zeiss Tessar 35mm f/3.5 T*"], [C_ICONS, C_PNS, C_STREET], "pointAndShoot", "r3x2", "fujifilm_date", FILM_135, "an_golden_200", "pointAndShoot", True, "Pocketable weather-resistant plastic classic with punchy Zeiss Tessar contrast.", "Raw candid street, nightlife and spontaneous memories.", {"contrast": 0.05, "grainScale": 1.05}),
        ("yashica_t5", "yashica", "Yashica T5", "Yashica T5", 1996, "35mm Point-and-Shoot", "35mm Film (36×24mm)", ["135"], "Fixed Carl Zeiss Tessar 35mm f/3.5", ["Fixed Zeiss Tessar 35mm f/3.5 T*"], [C_PNS, C_STREET], "pointAndShoot", "r3x2", "fujifilm_date", FILM_135, "an_everyday_400", "pointAndShoot", True, "T4 Super with waist-level Super Scope finder for discreet low-angle candids.", "Hip-level street photography and everyday snapshots.", {"contrast": 0.05, "grainScale": 1.05}),
        ("yashica_electro35", "yashica", "Yashica Electro 35", "Electro 35", 1966, "35mm Aperture-Priority Rangefinder", "35mm Film (36×24mm)", ["135"], "Fixed Yashinon-DX 45mm f/1.7", ["Fixed Yashinon-DX 45mm f/1.7"], [C_RF, C_JP], "rangefinder", "r3x2", "fujifilm_date", FILM_135, "an_portrait_400", "classicRangefinder", True, "Low-light 1960s rangefinder classic with fast 45mm f/1.7 lens.", "Evening walks, warm portraits and nostalgic 35mm.", {"temperature": 4, "highlightSoftness": 12}),
        ("yashica_mat124g", "yashica", "Yashica Mat-124G", "Mat-124G", 1970, "6×6 Twin-Lens Reflex", "120 Medium Format (6×6)", ["120"], "Fixed Yashinon 80mm f/3.5", ["Fixed Yashinon 80mm f/3.5"], [C_MF, C_JP], "mediumFormat", "r1x1", "hasselblad_square_fine_art", FILM_120, "an_mono_400", "tlr", True, "Classic Japanese 6×6 TLR offering effortless waist-level square photography.", "Square street portraits, travel and monochrome studies.", {"highlightSoftness": 12, "grainScale": 0.88}),
    ]:
        items.append(cam(
            cid, mfg, name, short, yr, ctype, "analogue", fmt_l, fmts, mount, lenses, cols,
            exp, asp, frame, films, def_f, sil, desc, best, cref, fixed=fixed, rendering=rend,
        ))

    # =========================================================================
    # G. NIKON (15 models — F through F6, FM2/FE2/FM3A, 35Ti/28Ti, D700/D850/Zf/Z8)
    # =========================================================================
    f_lenses = ["Nikkor 35mm f/1.4 AI-S", "Nikkor 50mm f/1.4 AI-S", "Nikkor 28mm f/2.8 AI-S", "Nikkor 105mm f/2.5 AI-S"]
    z_lenses = ["NIKKOR Z 40mm f/2 SE", "NIKKOR Z 35mm f/1.8 S", "NIKKOR Z 50mm f/1.2 S", "NIKKOR Z 85mm f/1.8 S"]
    nref = "https://imaging.nikon.com/imaging/information/chronicle/"

    for nid, name, short, yr, ctype, cat, fmt_l, fmts, mount, lenses, cols, exp, frame, films, def_f, sil, fixed, desc, best, rend in [
        ("nikon_f", "Nikon F", "Nikon F", 1959, "Modular 35mm Pro SLR", "analogue", "35mm Film (36×24mm)", ["135"], "Nikon F", f_lenses, [C_ICONS, C_SLR, C_JP], "standard", "contact_film", FILM_135, "an_trix_400", "slrMirrorless", False, "The 1959 photojournalism icon that defined the modern professional SLR.", "Documentary B&W, reportage and classic street.", {"contrast": 0.04, "highlightSoftness": 10}),
        ("nikon_f2", "Nikon F2", "Nikon F2", 1971, "Mechanical 35mm Pro SLR", "analogue", "35mm Film (36×24mm)", ["135"], "Nikon F", f_lenses, [C_SLR, C_JP], "standard", "contact_film", FILM_135, "an_trix_400", "slrMirrorless", False, "Peak all-mechanical Nikon F-body with 1/2000s titanium shutter.", "Photojournalism, travel and rugged documentary.", {"contrast": 0.04, "highlightSoftness": 10}),
        ("nikon_f3", "Nikon F3", "Nikon F3", 1980, "Giugiaro Pro 35mm SLR", "analogue", "35mm Film (36×24mm)", ["135"], "Nikon F", f_lenses, [C_ICONS, C_SLR, C_STREET, C_JP], "standard", "contact_film", FILM_135, "an_trix_400", "slrMirrorless", False, "Giorgetto Giugiaro-designed red-stripe pro SLR with legendary HP viewfinder.", "Photojournalism, street essays and editorial film.", {"contrast": 0.04, "clarity": 5, "highlightSoftness": 10}),
        ("nikon_f4", "Nikon F4", "Nikon F4", 1988, "Autofocus Pro 35mm SLR", "analogue", "35mm Film (36×24mm)", ["135"], "Nikon F (AF/AI-S)", f_lenses, [C_SLR, C_JP], "standard", "leica_minimal", FILM_135, "an_portrait_400", "slrMirrorless", False, "Traditional knob-driven pro autofocus SLR with matrix metering.", "Documentary, travel and editorial action.", {"clarity": 4, "highlightSoftness": 8}),
        ("nikon_f5", "Nikon F5", "Nikon F5", 1996, "High-Speed Pro 35mm SLR", "analogue", "35mm Film (36×24mm)", ["135"], "Nikon F (AF-S/AF-D)", f_lenses, [C_SLR, C_JP], "standard", "leica_minimal", FILM_135, "an_vivid_100", "slrMirrorless", False, "RGB 3D Color Matrix metering powerhouse built for demanding assignments.", "Action, wildlife and precision slide film.", {"clarity": 6}),
        ("nikon_f6", "Nikon F6", "Nikon F6", 2004, "Final Flagship 35mm SLR", "analogue", "35mm Film (36×24mm)", ["135"], "Nikon F (AF-S/AI-S)", f_lenses, [C_SLR, C_JP], "standard", "leica_minimal", FILM_135, "an_portrait_400", "slrMirrorless", False, "The pinnacle of 35mm SLR engineering with whisper-quiet shutter.", "Portraits, weddings and refined 35mm colour.", {"clarity": 6, "highlightSoftness": 8}),
        ("nikon_fm2", "Nikon FM2", "FM2", 1982, "Mechanical 35mm SLR", "analogue", "35mm Film (36×24mm)", ["135"], "Nikon F", f_lenses, [C_ICONS, C_SLR, C_JP], "standard", "contact_film", FILM_135, "an_mono_400", "slrMirrorless", False, "Compact all-mechanical 1/4000s workhorse built to shoot anywhere.", "Travel, street documentary and everyday film.", {"contrast": 0.03, "highlightSoftness": 10}),
        ("nikon_fe2", "Nikon FE2", "FE2", 1983, "Aperture-Priority 35mm SLR", "analogue", "35mm Film (36×24mm)", ["135"], "Nikon F", f_lenses, [C_SLR, C_JP], "standard", "leica_minimal", FILM_135, "an_portrait_400", "slrMirrorless", False, "Match-needle aperture-priority classic with 1/4000s titanium shutter.", "Fast street shooting and candid portraits.", {"highlightSoftness": 10}),
        ("nikon_fm3a", "Nikon FM3A", "FM3A", 2001, "Hybrid Mechanical/AE SLR", "analogue", "35mm Film (36×24mm)", ["135"], "Nikon F", f_lenses, [C_SLR, C_JP], "standard", "leica_minimal", FILM_135, "an_portrait_400", "slrMirrorless", False, "Unique hybrid shutter offering full mechanical reliability plus aperture priority.", "Travel, documentary and heirloom 35mm shooting.", {"highlightSoftness": 10}),
        ("nikon_35ti", "Nikon 35Ti", "35Ti", 1993, "Titanium 35mm Compact", "analogue", "35mm Film (36×24mm)", ["135"], "Fixed Nikkor 35mm f/2.8", ["Fixed Nikkor 35mm f/2.8"], [C_PNS, C_JP], "pointAndShoot", "fujifilm_date", FILM_135, "an_golden_200", "pointAndShoot", True, "Seiko analog-dial titanium compact with crisp 35mm Nikkor glass.", "Daily memories, travel and candid portraits.", {"contrast": 0.04, "highlightSoftness": 8}),
        ("nikon_28ti", "Nikon 28Ti", "28Ti", 1994, "Wide Titanium 35mm Compact", "analogue", "35mm Film (36×24mm)", ["135"], "Fixed Nikkor 28mm f/2.8", ["Fixed Nikkor 28mm f/2.8"], [C_PNS, C_STREET, C_JP], "pointAndShoot", "fujifilm_date", FILM_135, "an_portrait_400", "pointAndShoot", True, "Black-titanium 28mm sibling of the 35Ti prized for sharp wide street candids.", "Street photography, interiors and travel diaries.", {"contrast": 0.04, "clarity": 5}),
        ("nikon_d700", "Nikon D700", "D700", 2008, "Full-Frame Digital SLR", "digital", "Digital DSLR Style (3:2)", ["digital"], "Nikon F", f_lenses, [C_ICONS, C_DIG], "standard", "leica_minimal", DIG_CLASSIC, "de_soft_warm", "slrMirrorless", False, "Cult 12MP full-frame DSLR loved for its warm, organic filmic colour.", "Portraits, weddings and atmospheric low-light.", {"temperature": 4, "highlightSoftness": 12, "grainScale": 0.90}),
        ("nikon_d850", "Nikon D850", "D850", 2017, "High-Res Full-Frame DSLR", "digital", "Digital DSLR Style (3:2)", ["digital"], "Nikon F", f_lenses, [C_DIG], "standard", "leica_minimal", DIG_CLASSIC, "nd_landscape", "slrMirrorless", False, "Benchmark high-dynamic-range DSLR with clean, authoritative colour.", "Landscapes, studio portraits and fine detail.", {"clarity": 8, "sharpness": 6, "grainScale": 0.65}),
        ("nikon_zf", "Nikon Zf", "Zf", 2023, "Heritage Full-Frame Mirrorless", "digital", "Digital Mirrorless (3:2)", ["digital"], "Nikon Z", z_lenses, [C_DIG, C_STREET], "standard", "leica_minimal", DIG_CLASSIC, "de_monochrome_detail", "slrMirrorless", False, "FM2-inspired full-frame mirrorless with dedicated B&W switch and rich tonality.", "Street B&W, travel and tactile everyday photography.", {"contrast": 0.03, "highlightSoftness": 10}),
        ("nikon_z8", "Nikon Z8", "Z8", 2023, "Flagship Full-Frame Mirrorless", "digital", "Digital Mirrorless (3:2)", ["digital"], "Nikon Z", z_lenses, [C_DIG, C_FASHION], "standard", "leica_minimal", DIG_CLASSIC, "nd_natural", "slrMirrorless", False, "Modern full-frame flagship delivering clean whites and accurate skin.", "Editorial, portraits and demanding documentary.", {"clarity": 6, "grainScale": 0.65}),
    ]:
        items.append(cam(
            nid, "nikon", name, short, yr, ctype, cat, fmt_l, fmts, mount, lenses, cols,
            exp, "r3x2", frame, films, def_f, sil, desc, best, nref, fixed=fixed, rendering=rend,
        ))

    # =========================================================================
    # H. CANON (13 models — Canonet, FD SLRs, EF film/digital, RF, PowerShot)
    # =========================================================================
    fd_lenses = ["Canon FD 50mm f/1.4 S.S.C.", "Canon FD 28mm f/2.8", "Canon FD 85mm f/1.8"]
    ef_lenses = ["Canon EF 50mm f/1.2L USM", "Canon EF 35mm f/1.4L", "Canon EF 85mm f/1.2L II"]
    rf_lenses = ["Canon RF 50mm f/1.2L", "Canon RF 28-70mm f/2L", "Canon RF 85mm f/1.2L"]
    canref = "https://global.canon/en/c-museum/"

    for cid, name, short, yr, ctype, cat, fmt_l, fmts, mount, lenses, cols, exp, asp, frame, films, def_f, sil, fixed, desc, best, rend in [
        ("canon_ql17", "Canon Canonet QL17 G-III", "QL17 G-III", 1972, "Compact 35mm Rangefinder", "analogue", "35mm Film (36×24mm)", ["135"], "Fixed Canon 40mm f/1.7", ["Fixed Canon 40mm f/1.7"], [C_RF, C_STREET, C_JP], "rangefinder", "r3x2", "fujifilm_date", FILM_135, "an_golden_200", "classicRangefinder", True, "Beloved pocketable quick-load 40mm f/1.7 rangefinder.", "Everyday street candids and warm travel rolls.", {"temperature": 3, "highlightSoftness": 10}),
        ("canon_ae1", "Canon AE-1", "AE-1", 1976, "35mm Film SLR", "analogue", "35mm Film (36×24mm)", ["135"], "Canon FD", fd_lenses, [C_ICONS, C_SLR, C_JP], "standard", "r3x2", "fujifilm_date", FILM_135, "an_golden_200", "slrMirrorless", False, "Microprocessor-controlled 1970s icon that made 35mm SLRs universal.", "Nostalgic family rolls, travel and everyday 35mm.", {"temperature": 3, "highlightSoftness": 10}),
        ("canon_ae1p", "Canon AE-1 Program", "AE-1P", 1981, "Program 35mm SLR", "analogue", "35mm Film (36×24mm)", ["135"], "Canon FD", fd_lenses, [C_SLR, C_JP], "standard", "r3x2", "fujifilm_date", FILM_135, "an_everyday_400", "slrMirrorless", False, "Effortless Program-mode FD classic for spontaneous 35mm shooting.", "Daily snapshots, travel and beginner film.", {"highlightSoftness": 10}),
        ("canon_a1", "Canon A-1", "A-1", 1978, "Multi-Mode 35mm SLR", "analogue", "35mm Film (36×24mm)", ["135"], "Canon FD", fd_lenses, [C_SLR, C_JP], "standard", "r3x2", "contact_film", FILM_135, "an_portrait_400", "slrMirrorless", False, "First SLR with all four PASM exposure modes and red LED finder readout.", "Creative 35mm shooting and vintage colour.", {"highlightSoftness": 10}),
        ("canon_f1", "Canon F-1", "F-1", 1971, "Mechanical Pro 35mm SLR", "analogue", "35mm Film (36×24mm)", ["135"], "Canon FD", fd_lenses, [C_SLR, C_JP], "standard", "r3x2", "contact_film", FILM_135, "an_trix_400", "slrMirrorless", False, "Heavy-duty brass mechanical FD flagship built for harsh assignments.", "Documentary B&W and classic reportage.", {"contrast": 0.04, "highlightSoftness": 10}),
        ("canon_new_f1", "Canon New F-1", "New F-1", 1981, "Hybrid Pro 35mm SLR", "analogue", "35mm Film (36×24mm)", ["135"], "Canon FD", fd_lenses, [C_SLR, C_JP], "standard", "r3x2", "leica_minimal", FILM_135, "an_portrait_400", "slrMirrorless", False, "Modular electromechanical FD pro body with interchangeable prisms.", "Editorial 35mm and documentary work.", {"contrast": 0.03, "highlightSoftness": 10}),
        ("canon_eos1v", "Canon EOS-1V", "EOS-1V", 2000, "Pro Autofocus 35mm SLR", "analogue", "35mm Film (36×24mm)", ["135"], "Canon EF", ef_lenses, [C_SLR, C_FASHION, C_JP], "standard", "r3x2", "leica_minimal", FILM_135, "an_portrait_400", "slrMirrorless", False, "Canon's final weather-sealed pro 35mm body sharing modern EF L lenses.", "Fast fashion, weddings and editorial portraits.", {"clarity": 6, "highlightSoftness": 8}),
        ("canon_eos3", "Canon EOS 3", "EOS 3", 1998, "Eye-Control 35mm SLR", "analogue", "35mm Film (36×24mm)", ["135"], "Canon EF", ef_lenses, [C_SLR, C_JP], "standard", "r3x2", "leica_minimal", FILM_135, "an_portrait_400", "slrMirrorless", False, "45-point autofocus EF film body famed for eye-controlled focus selection.", "Candid events, portraits and travel.", {"clarity": 4, "highlightSoftness": 8}),
        ("canon_5d", "Canon EOS 5D", "5D Classic", 2005, "Full-Frame Digital SLR", "digital", "Digital DSLR Style (3:2)", ["digital"], "Canon EF", ef_lenses, [C_ICONS, C_DIG], "standard", "r3x2", "leica_minimal", DIG_CLASSIC, "de_soft_warm", "slrMirrorless", False, "Cult 12.8MP '5D Classic' prized for warm skin tones and velvety colour.", "Warm portraits, golden hour and nostalgic digital.", {"temperature": 6, "highlightSoftness": 14, "grainScale": 0.90}),
        ("canon_5d2", "Canon EOS 5D Mark II", "5D Mk II", 2008, "Full-Frame Digital SLR", "digital", "Digital DSLR Style (3:2)", ["digital"], "Canon EF", ef_lenses, [C_DIG, C_FASHION], "standard", "r3x2", "leica_minimal", DIG_CLASSIC, "nd_portrait", "slrMirrorless", False, "Landmark full-frame DSLR that defined late-2000s editorial colour.", "Portraits, weddings and cinematic stills.", {"temperature": 4, "highlightSoftness": 12, "grainScale": 0.80}),
        ("canon_5d3", "Canon EOS 5D Mark III", "5D Mk III", 2012, "Full-Frame Digital SLR", "digital", "Digital DSLR Style (3:2)", ["digital"], "Canon EF", ef_lenses, [C_DIG, C_FASHION], "standard", "r3x2", "leica_minimal", DIG_CLASSIC, "nd_portrait", "slrMirrorless", False, "Balanced workhorse full-frame DSLR with warm, pleasing skin reproduction.", "Weddings, editorial portraits and documentary.", {"temperature": 3, "highlightSoftness": 10, "grainScale": 0.75}),
        ("canon_r5", "Canon EOS R5", "EOS R5", 2020, "Full-Frame Mirrorless", "digital", "Digital Mirrorless (3:2)", ["digital"], "Canon RF", rf_lenses, [C_DIG, C_FASHION], "standard", "r3x2", "leica_minimal", DIG_CLASSIC, "nd_natural", "slrMirrorless", False, "Modern high-resolution RF mirrorless with clean Canon portrait colour.", "Editorial fashion, portraits and landscapes.", {"clarity": 6, "grainScale": 0.65}),
        ("canon_g7x2", "Canon PowerShot G7 X Mark II", "G7 X II", 2016, "Pocket Digital Compact", "digital", "Digital Compact (3:2)", ["digital"], "Fixed 24-100mm f/1.8-2.8 eq.", ["Fixed 24-100mm f/1.8-2.8 eq."], [C_PNS, C_DIG], "pointAndShoot", "r3x2", "fujifilm_date", DIG_CLASSIC, "de_soft_warm", "pointAndShoot", True, "Beloved pocket compact known for warm flash portraits and effortless travel colour.", "Casual portraits, nights out and travel diaries.", {"temperature": 5, "saturation": 0.04, "highlightSoftness": 10}),
    ]:
        items.append(cam(
            cid, "canon", name, short, yr, ctype, cat, fmt_l, fmts, mount, lenses, cols,
            exp, asp, frame, films, def_f, sil, desc, best, canref, fixed=fixed, rendering=rend,
        ))

    # =========================================================================
    # I. OLYMPUS (10 models — PEN F/FT half-frame, OM-1/2/4Ti, XA/XA2, Mju/Mju-II, PEN-F digital)
    # =========================================================================
    om_lenses = ["Zuiko 50mm f/1.4", "Zuiko 28mm f/2.8", "Zuiko 35mm f/2", "Zuiko 85mm f/2"]
    pen_lenses = ["F.Zuiko Auto-S 38mm f/1.8", "G.Zuiko Auto-W 20mm f/3.5", "E.Zuiko 100mm f/3.5"]
    oref = "https://www.olympus-global.com/technology/museum/"

    for oid, name, short, yr, ctype, cat, fmt_l, fmts, mount, lenses, cols, exp, asp, frame, films, def_f, sil, fixed, desc, best, rend in [
        ("olympus_pen_f", "Olympus PEN F", "PEN F", 1963, "Half-Frame 35mm SLR", "analogue", "35mm Half-Frame (24×18mm)", ["135"], "Olympus PEN F", pen_lenses, [C_JP, C_SLR], "halfFrame", "rHalfFrame", "half_frame_border", FILM_135, "an_portrait_400", "halfFrame", False, "Ingenious rotary-shutter half-frame SLR with flat gothic-F top plate.", "Vertical half-frame stories and diptych essays.", {"highlightSoftness": 10, "grainScale": 1.15}),
        ("olympus_pen_ft", "Olympus PEN FT", "PEN FT", 1966, "Metered Half-Frame SLR", "analogue", "35mm Half-Frame (24×18mm)", ["135"], "Olympus PEN F", pen_lenses, [C_ICONS, C_JP, C_SLR], "halfFrame", "rHalfFrame", "half_frame_border", FILM_135, "an_golden_200", "halfFrame", False, "TTL-metered half-frame SLR classic producing 72 vertical frames per roll.", "Half-frame travel diaries, diptychs and street pairs.", {"highlightSoftness": 10, "grainScale": 1.15}),
        ("olympus_om1", "Olympus OM-1", "OM-1", 1972, "Ultra-Compact 35mm SLR", "analogue", "35mm Film (36×24mm)", ["135"], "Olympus OM", om_lenses, [C_ICONS, C_SLR, C_JP], "standard", "r3x2", "contact_film", FILM_135, "an_mono_400", "slrMirrorless", False, "Yoshihisa Maitani's ultra-compact mechanical SLR with huge viewfinder.", "Travel, street photography and lightweight 35mm.", {"highlightSoftness": 10}),
        ("olympus_om2", "Olympus OM-2", "OM-2", 1975, "OTF-Metered 35mm SLR", "analogue", "35mm Film (36×24mm)", ["135"], "Olympus OM", om_lenses, [C_SLR, C_JP], "standard", "r3x2", "leica_minimal", FILM_135, "an_portrait_400", "slrMirrorless", False, "Pioneered real-time off-the-film auto exposure for effortless night shooting.", "Dusk, interiors and travel reportage.", {"highlightSoftness": 10}),
        ("olympus_om4ti", "Olympus OM-4Ti", "OM-4Ti", 1986, "Titanium Multi-Spot SLR", "analogue", "35mm Film (36×24mm)", ["135"], "Olympus OM", om_lenses, [C_SLR, C_JP], "standard", "r3x2", "leica_minimal", FILM_135, "an_vivid_100", "slrMirrorless", False, "Titanium-bodied multi-spot metering masterpiece for precision highlight/shadow control.", "Fine-art landscapes and precision slide film.", {"clarity": 5, "highlightSoftness": 10}),
        ("olympus_xa", "Olympus XA", "XA", 1979, "Clamshell 35mm Rangefinder", "analogue", "35mm Film (36×24mm)", ["135"], "Fixed Zuiko 35mm f/2.8", ["Fixed Zuiko 35mm f/2.8"], [C_ICONS, C_PNS, C_RF, C_STREET, C_JP], "pointAndShoot", "r3x2", "fujifilm_date", FILM_135, "an_portrait_400", "pointAndShoot", True, "Pocket clamshell aperture-priority rangefinder with signature soft-corner Zuiko vignette.", "Always-in-your-pocket street photography and candid travel.", {"contrast": 0.03, "highlightSoftness": 10}),
        ("olympus_xa2", "Olympus XA2", "XA2", 1980, "Zone-Focus Clamshell 35mm", "analogue", "35mm Film (36×24mm)", ["135"], "Fixed Zuiko 35mm f/3.5", ["Fixed Zuiko 35mm f/3.5"], [C_PNS, C_STREET, C_JP], "pointAndShoot", "r3x2", "fujifilm_date", FILM_135, "an_golden_200", "pointAndShoot", True, "Fast 3-zone focus clamshell compact for instant grab-and-shoot snaps.", "Everyday snapshots and spontaneous street candids.", {"contrast": 0.03}),
        ("olympus_mju", "Olympus Mju", "Mju-1", 1991, "Autofocus 35mm Compact", "analogue", "35mm Film (36×24mm)", ["135"], "Fixed Olympus 35mm f/3.5", ["Fixed Olympus 35mm f/3.5"], [C_PNS, C_JP], "pointAndShoot", "r3x2", "fujifilm_date", FILM_135, "an_golden_200", "pointAndShoot", True, "Sleek ergonomic sliding-door point-and-shoot with crisp 35mm rendering.", "Family albums, parties and casual travel.", {"contrast": 0.03}),
        ("olympus_mjuii", "Olympus Mju-II", "Mju-II", 1997, "Fast-Lens 35mm Compact", "analogue", "35mm Film (36×24mm)", ["135"], "Fixed Olympus 35mm f/2.8", ["Fixed Olympus 35mm f/2.8"], [C_ICONS, C_PNS, C_STREET, C_JP], "pointAndShoot", "r3x2", "fujifilm_date", FILM_135, "an_golden_200", "pointAndShoot", True, "Cult pocket 35mm f/2.8 weather-sealed compact with punchy flash nostalgia.", "Family memories, nights out and effortless travel.", {"contrast": 0.04, "temperature": 3}),
        ("olympus_penf_dig", "Olympus PEN-F Digital", "PEN-F (Dig)", 2016, "Micro Four Thirds Digital", "digital", "Digital MFT Style (4:3)", ["digital"], "Micro Four Thirds", ["M.Zuiko 17mm f/1.8", "M.Zuiko 25mm f/1.8", "M.Zuiko 45mm f/1.8"], [C_STREET, C_DIG], "standard", "r4x3", "leica_minimal", DIG_CLASSIC, "de_monochrome_detail", "compactRangefinder", False, "Front Creative-Dial heritage mirrorless prized for crisp monochrome profiles.", "Street monochrome, travel and compact everyday carry.", {"contrast": 0.05, "clarity": 6}),
    ]:
        items.append(cam(
            oid, "olympus", name, short, yr, ctype, cat, fmt_l, fmts, mount, lenses, cols,
            exp, asp, frame, films, def_f, sil, desc, best, oref, fixed=fixed, rendering=rend,
        ))

    # =========================================================================
    # J. ROLLEIFLEX & ROLLEI (8 models — TLRs + 6008 + Rollei 35/35S)
    # =========================================================================
    rref = "https://camerapedia.fandom.com/wiki/Rolleiflex"
    for rid, name, short, yr, ctype, fmt_l, fmts, mount, lenses, cols, exp, asp, frame, films, def_f, sil, fixed, desc, best, rend in [
        ("rollei_automat", "Rolleiflex Automat", "Automat", 1937, "6×6 Twin-Lens Reflex", "120 Medium Format (6×6)", ["120"], "Fixed Zeiss Tessar 75mm f/3.5", ["Fixed Zeiss Tessar 75mm f/3.5"], [C_MF], "mediumFormat", "r1x1", "hasselblad_square_fine_art", FILM_120, "an_trix_400", "tlr", True, "Pre-war automatic-feeler TLR that set the template for square documentary.", "Timeless B&W street portraits and square reportage.", {"highlightSoftness": 14, "grainScale": 0.92}),
        ("rollei_28c", "Rolleiflex 2.8C", "2.8C", 1953, "6×6 Twin-Lens Reflex", "120 Medium Format (6×6)", ["120"], "Fixed Zeiss Planar / Xenotar 80mm f/2.8", ["Fixed Planar 80mm f/2.8 (10-blade)"], [C_MF, C_FASHION], "mediumFormat", "r1x1", "hasselblad_square_fine_art", FILM_120, "an_mono_400", "tlr", True, "First 10-blade circular-aperture Planar/Xenotar 2.8 TLR with creamy bokeh.", "Classic square portraiture and soft editorial B&W.", {"highlightSoftness": 15, "grainScale": 0.88}),
        ("rollei_28f", "Rolleiflex 2.8F", "2.8F", 1960, "6×6 Twin-Lens Reflex", "120 Medium Format (6×6)", ["120"], "Fixed Zeiss Planar 80mm f/2.8", ["Fixed Zeiss Planar 80mm f/2.8"], [C_ICONS, C_MF, C_STREET, C_FASHION], "mediumFormat", "r1x1", "hasselblad_square_fine_art", FILM_120, "an_mono_400", "tlr", True, "The definitive waist-level 6×6 TLR — quiet leaf shutter and luminous Planar 80mm.", "Square documentary, intimate portraits and street essays.", {"highlightSoftness": 15, "clarity": 4, "grainScale": 0.84}),
        ("rollei_35f", "Rolleiflex 3.5F", "3.5F", 1958, "6×6 Twin-Lens Reflex", "120 Medium Format (6×6)", ["120"], "Fixed Zeiss Planar 75mm f/3.5", ["Fixed Zeiss Planar 75mm f/3.5"], [C_MF, C_STREET], "mediumFormat", "r1x1", "hasselblad_square_fine_art", FILM_120, "an_portrait_400", "tlr", True, "Slightly wider 75mm Planar TLR celebrated for razor-sharp edge-to-edge clarity.", "Travel square documentary and environmental portraits.", {"highlightSoftness": 14, "clarity": 5, "grainScale": 0.84}),
        ("rollei_6008", "Rolleiflex 6008 Integral", "6008", 1995, "Electronic 6×6 SLR", "120 Medium Format (6×6)", ["120"], "Rollei 6000 (PQ/PQS)", ["Schneider Xenotar 80mm f/2.8 PQS", "Zeiss Planar 80mm f/2.8 PQ", "Schneider 180mm f/2.8 Tele-Xenar"], [C_MF, C_FASHION], "mediumFormat", "r1x1", "hasselblad_editorial", FILM_120, "an_portrait_160", "mediumFormatCube", False, "High-tech 6×6 leaf-shutter SLR pairing German precision with Schneider PQS glass.", "Commercial fashion and studio square portraiture.", {"clarity": 6, "highlightSoftness": 12, "grainScale": 0.80}),
        ("rollei_cord_vb", "Rolleicord Vb", "Rolleicord Vb", 1962, "6×6 Twin-Lens Reflex", "120 Medium Format (6×6)", ["120"], "Fixed Schneider Xenar 75mm f/3.5", ["Fixed Schneider Xenar 75mm f/3.5"], [C_MF], "mediumFormat", "r1x1", "hasselblad_square_fine_art", FILM_120, "an_mono_400", "tlr", True, "Lightweight knob-wind TLR with crisp Xenar lens and interchangeable finder.", "Lightweight square travel and monochrome portraits.", {"highlightSoftness": 13, "grainScale": 0.88}),
        ("rollei_35", "Rollei 35", "Rollei 35", 1966, "Scale-Focus Pocket 35mm", "35mm Film (36×24mm)", ["135"], "Fixed Zeiss Tessar 40mm f/3.5", ["Fixed Zeiss Tessar 40mm f/3.5"], [C_ICONS, C_PNS, C_STREET], "pointAndShoot", "r3x2", "fujifilm_date", FILM_135, "an_golden_200", "pointAndShoot", True, "Tiny metal scale-focus 35mm engineering marvel with collapsible 40mm Tessar.", "Ultra-compact street photography and travel pockets.", {"contrast": 0.04, "clarity": 4}),
        ("rollei_35s", "Rollei 35S", "Rollei 35S", 1974, "Scale-Focus Pocket 35mm", "35mm Film (36×24mm)", ["135"], "Fixed Rollei HFT Sonnar 40mm f/2.8", ["Fixed HFT Sonnar 40mm f/2.8"], [C_PNS, C_STREET], "pointAndShoot", "r3x2", "fujifilm_date", FILM_135, "an_portrait_400", "pointAndShoot", True, "Upgraded 40mm f/2.8 Sonnar pocket classic with rich contrast and punch.", "Discreet street zones and vibrant colour negative.", {"contrast": 0.05, "clarity": 5}),
    ]:
        items.append(cam(
            rid, "rollei", name, short, yr, ctype, "analogue", fmt_l, fmts, mount, lenses, cols,
            exp, asp, frame, films, def_f, sil, desc, best, rref, fixed=fixed, rendering=rend,
        ))

    # =========================================================================
    # K. RICOH GR (8 models — GR1, GR1v, GR21, GR Digital, GR, GR II, GR III, GR IIIx)
    # =========================================================================
    grref = "https://www.ricoh-imaging.co.jp/english/products/gr-3/"
    for gid, name, short, yr, ctype, cat, fmt_l, fmts, mount, lenses, cols, exp, frame, films, def_f, desc, best, rend in [
        ("ricoh_gr1", "Ricoh GR1", "GR1", 1996, "Magnesium 28mm Film Compact", "analogue", "35mm Film (36×24mm)", ["135"], "Fixed GR 28mm f/2.8", ["Fixed GR 28mm f/2.8"], [C_STREET, C_PNS, C_JP], "pointAndShoot", "contact_film", FILM_135, "an_trix_400", "Ultra-thin magnesium 28mm street compact with instant snap-focus.", "One-handed street photography and gritty B&W.", {"contrast": 0.06, "clarity": 6}),
        ("ricoh_gr1v", "Ricoh GR1v", "GR1v", 2001, "Magnesium 28mm Film Compact", "analogue", "35mm Film (36×24mm)", ["135"], "Fixed GR 28mm f/2.8", ["Fixed GR 28mm f/2.8"], [C_ICONS, C_STREET, C_PNS, C_JP], "pointAndShoot", "contact_film", FILM_135, "an_trix_400", "Definitive film GR adding selectable snap-focus distances and manual ISO.", "High-contrast monochrome street and urban essays.", {"contrast": 0.06, "clarity": 8}),
        ("ricoh_gr21", "Ricoh GR21", "GR21", 2001, "Ultra-Wide 21mm Film Compact", "analogue", "35mm Film (36×24mm)", ["135"], "Fixed GR 21mm f/3.5", ["Fixed GR 21mm f/3.5"], [C_STREET, C_PNS, C_JP], "pointAndShoot", "contact_film", FILM_135, "an_mono_400", "Rare ultra-wide 21mm pocket film compact for immersive close-in street work.", "Dynamic street scenes, architecture and tight interiors.", {"contrast": 0.05, "clarity": 8}),
        ("ricoh_grd", "Ricoh GR Digital", "GR Digital", 2005, "CCD Street Digital Compact", "digital", "Digital CCD Style (4:3)", ["digital"], "Fixed GR 28mm f/2.4 eq.", ["Fixed GR 28mm f/2.4 eq."], [C_STREET, C_DIG], "pointAndShoot", "leica_monochrome", RICOH_DIG, "an_trix_400", "Small-sensor CCD original loved for gritty, high-contrast monochrome grain.", "Raw monochrome street snapshots.", {"contrast": 0.08, "grainScale": 1.20}),
        ("ricoh_gr", "Ricoh GR", "GR (APS-C)", 2013, "APS-C Digital Street Compact", "digital", "Digital Compact (3:2)", ["digital"], "Fixed GR 18.3mm f/2.8 (28mm eq.)", ["Fixed GR 28mm f/2.8 eq."], [C_STREET, C_DIG], "pointAndShoot", "leica_minimal", RICOH_DIG, "de_street_depth", "First APS-C GR delivering Positive Film colour and pocketable sharpness.", "Everyday urban street photography.", {"contrast": 0.06, "clarity": 6}),
        ("ricoh_gr2", "Ricoh GR II", "GR II", 2015, "APS-C Digital Street Compact", "digital", "Digital Compact (3:2)", ["digital"], "Fixed GR 18.3mm f/2.8 (28mm eq.)", ["Fixed GR 28mm f/2.8 eq."], [C_STREET, C_DIG], "pointAndShoot", "leica_minimal", RICOH_DIG, "de_street_depth", "Refined APS-C street compact with built-in flash and punchy Positive Film.", "Street photography, flash candids and travel.", {"contrast": 0.06, "clarity": 6}),
        ("ricoh_gr3", "Ricoh GR III", "GR III", 2019, "APS-C Digital Street Compact", "digital", "Digital Compact (3:2)", ["digital"], "Fixed GR 18.3mm f/2.8 (28mm eq.)", ["Fixed GR 28mm f/2.8 eq."], [C_ICONS, C_STREET, C_DIG], "pointAndShoot", "leica_minimal", RICOH_DIG, "de_street_depth", "Pocketable 28mm street legend with instant snap-focus and deep blacks.", "Stealthy urban street photography and stark B&W.", {"contrast": 0.06, "clarity": 8, "shadowTone": -0.04}),
        ("ricoh_gr3x", "Ricoh GR IIIx", "GR IIIx", 2021, "40mm Digital Street Compact", "digital", "Digital Compact (3:2)", ["digital"], "Fixed GR 26.1mm f/2.8 (40mm eq.)", ["Fixed GR 40mm f/2.8 eq."], [C_ICONS, C_STREET, C_DIG], "pointAndShoot", "leica_minimal", RICOH_DIG, "jp_documentary_chrome", "Natural 40mm focal-length GR for calmer street frames and portraits.", "Everyday street, cafés and candid portraits.", {"contrast": 0.05, "clarity": 7}),
    ]:
        items.append(cam(
            gid, "ricoh", name, short, yr, ctype, cat, fmt_l, fmts, mount, lenses, cols,
            exp, "r4x3" if gid == "ricoh_grd" else "r3x2", frame, films, def_f, "compactRangefinder",
            desc, best, grref, fixed=True, rendering=rend,
        ))

    # =========================================================================
    # L. INSTANT & EXPERIMENTAL (13 models)
    # =========================================================================
    iref = "https://www.polaroid.com/"
    lomoref = "https://www.lomography.com/cameras"

    for eid, mfg, name, short, yr, ctype, fmt_l, fmts, mount, lenses, cols, exp, asp, frame, films, def_f, sil, desc, best, ref, rend in [
        ("polaroid_sx70", "polaroid", "Polaroid SX-70", "SX-70", 1972, "Folding Instant SLR", "Instant Square (79×79mm)", ["instant"], "Fixed 116mm f/8 Glass", ["Fixed 116mm f/8 4-element glass"], [C_ICONS, C_INSTANT], "instant", "rInstantSquare", "instant_print", FILM_INSTANT, "an_portrait_400", "instantFolding", "Edwin Land's iconic folding chrome-and-leather instant SLR with dreamy warm tones.", "Tactile instant portraits, still life and artful keepsakes.", iref, {"highlightSoftness": 18, "temperature": 6, "contrast": -0.04, "grainScale": 0.90}),
        ("polaroid_slr680", "polaroid", "Polaroid SLR 680", "SLR 680", 1982, "Sonar AF Instant SLR", "Instant Square (79×79mm)", ["instant"], "Fixed 116mm f/8 Glass", ["Fixed 116mm f/8 + Sonar AF"], [C_INSTANT], "instant", "rInstantSquare", "instant_print", FILM_INSTANT, "an_portrait_400", "instantFolding", "Folding 600-speed instant SLR adding sonar autofocus and integrated strobe.", "Instant flash portraits and candid gatherings.", iref, {"highlightSoftness": 16, "temperature": 5, "grainScale": 0.92}),
        ("polaroid_600", "polaroid", "Polaroid 600", "Polaroid 600", 1981, "Box Instant Camera", "Instant Square (79×79mm)", ["instant"], "Fixed 116mm f/11", ["Fixed 116mm f/11"], [C_INSTANT], "instant", "rInstantSquare", "instant_print", FILM_INSTANT, "an_golden_200", "instantBox", "Classic 1980s box instant camera with soft contrast and nostalgic colour.", "Parties, family snapshots and casual instant squares.", iref, {"highlightSoftness": 16, "temperature": 6, "contrast": -0.03}),
        ("polaroid_spectra", "polaroid", "Polaroid Spectra", "Spectra", 1986, "Wide-Format Instant", "Instant Wide (92×73mm)", ["instant"], "Fixed Quintic 125mm f/10", ["Fixed Quintic 125mm f/10"], [C_INSTANT], "instant", "rSpectra", "instant_print", FILM_INSTANT, "an_portrait_400", "instantBox", "Wider rectangular instant format prized for landscapes and group shots.", "Wide instant portraits and travel keepsakes.", iref, {"highlightSoftness": 16, "temperature": 4}),
        ("fuji_instax_mini90", "fujifilm", "Fujifilm Instax Mini 90", "Instax 90", 2013, "Instant Mini Camera", "Instax Mini (62×46mm)", ["instant"], "Fixed 60mm f/12.7", ["Fixed 60mm f/12.7"], [C_INSTANT, C_JP], "instant", "rInstaxMini", "instant_print", FILM_INSTANT, "an_pro_400h", "instantBox", "Retro-styled Instax Mini with clean pastel whites and crisp credit-card prints.", "Everyday instants, friends and pocket scrapbooks.", fref, {"highlightSoftness": 14, "contrast": 0.03}),
        ("fuji_instax_wide300", "fujifilm", "Fujifilm Instax Wide 300", "Instax Wide", 2014, "Instant Wide Camera", "Instax Wide (99×62mm)", ["instant"], "Fixed 95mm f/14", ["Fixed 95mm f/14"], [C_INSTANT, C_JP], "instant", "rInstaxWide", "instant_print", FILM_INSTANT, "an_pro_400h", "instantBox", "Double-wide Instax format ideal for environmental scenes and group memories.", "Wide instant landscapes, parties and editorial snapshots.", fref, {"highlightSoftness": 14, "contrast": 0.02}),
        ("kodak_brownie_no2", "kodak", "Kodak Brownie No. 2", "Brownie No. 2", 1901, "120 Box Camera", "120 Medium Format (6×9)", ["120"], "Fixed Meniscus ~100mm f/11", ["Fixed Meniscus f/11"], [C_EXP, C_MF], "mediumFormat", "r6x9", "contact_film", FILM_120, "an_mono_400", "instantBox", "The 1901 box camera that introduced 120 roll film to everyday photography.", "Nostalgic soft-focus monochrome and vintage family albums.", "https://www.eastman.org/", {"highlightSoftness": 18, "contrast": -0.05, "sharpness": -12, "grainScale": 1.05}),
        ("holga_120n", "lomography", "Holga 120N", "Holga 120N", 1982, "Lo-Fi 6×6 Toy Camera", "120 Medium Format (6×6)", ["120"], "Fixed Plastic 60mm f/8", ["Fixed Plastic 60mm f/8"], [C_ICONS, C_EXP, C_MF], "mediumFormat", "r1x1", "contact_film", FILM_120, "an_golden_200", "instantBox", "Cult plastic 6×6 medium-format camera with soft corners and dreamy warmth.", "Dreamlike square snapshots, lo-fi art and nostalgic essays.", lomoref, {"highlightSoftness": 16, "sharpness": -10, "temperature": 4, "grainScale": 1.05}),
        ("diana_f_plus", "lomography", "Diana F+", "Diana F+", 2007, "Lo-Fi 6×6 Toy Camera", "120 Medium Format (6×6)", ["120"], "Plastic 75mm f/8", ["Plastic 75mm f/8"], [C_EXP, C_MF], "mediumFormat", "r1x1", "contact_film", FILM_120, "an_portrait_400", "instantBox", "1960s-inspired plastic medium-format camera with soft dreamy highlight glow.", "Lo-fi square portraits and experimental colour rolls.", lomoref, {"highlightSoftness": 18, "sharpness": -12, "contrast": -0.03}),
        ("lomo_lca", "lomography", "Lomo LC-A", "Lomo LC-A", 1984, "Zone-Focus 35mm Compact", "35mm Film (36×24mm)", ["135"], "Fixed Minitar-1 32mm f/2.8", ["Fixed Minitar-1 32mm f/2.8"], [C_EXP, C_PNS, C_STREET], "pointAndShoot", "r3x2", "fujifilm_date", FILM_135, "an_everyday_400", "pointAndShoot", "Russian-born zone-focus compact famed for rich saturation and natural vignette.", "Punchy street candids, travel and saturated colour.", lomoref, {"saturation": 0.10, "contrast": 0.06}),
        ("lomo_lc_wide", "lomography", "Lomo LC-Wide", "LC-Wide", 2011, "Ultra-Wide 17mm Compact", "35mm Film (36×24mm)", ["135"], "Fixed Minigon-1 17mm f/4.5", ["Fixed Minigon-1 17mm f/4.5"], [C_EXP, C_STREET], "pointAndShoot", "r3x2", "contact_film", FILM_135, "an_everyday_400", "pointAndShoot", "Ultra-wide 17mm multi-format compact supporting full, square and half-frame.", "Playful wide-angle street and architectural candids.", lomoref, {"saturation": 0.08, "contrast": 0.05}),
        ("lomo_sprocket_rocket", "lomography", "Lomography Sprocket Rocket", "Sprocket Rocket", 2010, "Sprocket-Hole Panoramic", "35mm Panoramic (65×24mm)", ["135"], "Fixed 30mm f/10.8", ["Fixed 30mm f/10.8"], [C_EXP, C_PANO], "panoramic", "r65x24", "contact_film", FILM_135, "an_golden_200", "panoramic", "Super-wide 35mm panoramic camera exposing edge-to-edge across the sprocket strip.", "Experimental panoramas and playful wide travel shots.", lomoref, {"saturation": 0.06, "contrast": 0.04}),
        ("lomo_horizon_perfekt", "lomography", "Lomography Horizon Perfekt", "Horizon Perfekt", 2005, "Swing-Lens 120° Panoramic", "35mm Panoramic (65×24mm)", ["135"], "Fixed MC 28mm f/2.8 Swing-Lens", ["Fixed MC 28mm f/2.8 Swing-Lens"], [C_EXP, C_PANO], "panoramic", "r65x24", "hasselblad_xpan", FILM_135, "an_vivid_100", "panoramic", "Mechanical rotating-lens panoramic camera capturing sweeping 120° vistas.", "Sweeping landscapes, urban skylines and kinetic panoramas.", lomoref, {"clarity": 6, "contrast": 0.04}),
    ]:
        items.append(cam(
            eid, mfg, name, short, yr, ctype, "analogue", fmt_l, fmts, mount, lenses, cols,
            exp, asp, frame, films, def_f, sil, desc, best, ref, fixed=True, rendering=rend,
        ))

    # =========================================================================
    # M. LARGE FORMAT 4×5 (6 models)
    # =========================================================================
    lf_lenses = ["Schneider Symmar-S 150mm f/5.6", "Rodenstock Grandagon-N 90mm f/4.5", "Nikkor-W 210mm f/5.6"]
    lfref = "https://www.largeformatphotography.info/"
    lf_note = "Smartphone capture cannot reproduce the physical resolution, image circle or bellows movements of a genuine 4×5 view camera; STILL. renders 4×5 sheet-film composition and tonal character."

    for lfid, name, short, yr, ctype, desc, best in [
        ("lf_speed_graphic", "Graflex Speed Graphic", "Speed Graphic", 1912, "4×5 Press Camera", "Iconic 1940s press-photographer 4×5 focal-plane field camera.", "Classic press portraits, dramatic B&W and documentary."),
        ("lf_linhof_technika", "Linhof Technika", "Technika 4×5", 1936, "4×5 Technical Field Camera", "Precision German folding metal 4×5 technical camera built for field mastery.", "Architecture, fine-art landscapes and museum prints."),
        ("lf_sinar_f2", "Sinar F2", "Sinar F2", 1986, "4×5 Field Monorail", "Swiss modular 4×5 monorail designed for portable architectural & field precision.", "Architecture, still life and deliberate landscapes."),
        ("lf_sinar_p2", "Sinar P2", "Sinar P2", 1984, "4×5 Studio Monorail", "Geared yaw-free Swiss studio monorail — benchmark of commercial large format.", "Studio still life, editorial portraits and fine art."),
        ("lf_toyo_45", "Toyo-View 45", "Toyo-View 45", 1978, "4×5 View Camera", "Dependable Japanese 4×5 view camera prized in studios and universities.", "Fine-art portraits, still life and architectural studies."),
        ("lf_wista_45", "Wista 45", "Wista 45", 1973, "4×5 Folding Field Camera", "Compact Japanese field camera bringing 4×5 sheet film into the mountains.", "Grand landscapes and natural-light 4×5 portraiture."),
    ]:
        items.append(cam(
            lfid, "largeFormat", name, short, yr, ctype, "analogue", "4×5 Sheet Film (120×96mm)", ["sheet4x5"],
            "Linhof/Sinar Lensboard (4×5)", lf_lenses, [C_LF, C_FASHION], "largeFormat",
            "r4x5", "large_format_gallery", FILM_4X5, "an_portrait_160", "largeFormatView",
            desc, best, lfref,
            aspects=["r4x5", "r8x10"],
            rendering={"highlightSoftness": 16, "clarity": 8, "grainScale": 0.55},
            notes=lf_note,
        ))

    return items


def main() -> None:
    cameras = build_cameras()
    ids = [c["id"] for c in cameras]
    assert len(ids) == len(set(ids)), "Duplicate camera IDs!"
    print(f"Generated {len(cameras)} unique heritage camera profiles.")

    # 1. Write assets/catalogs/cameras.json
    cat_dir = ROOT / "assets/catalogs"
    cat_dir.mkdir(parents=True, exist_ok=True)
    payload = {"schema": 1, "count": len(cameras), "cameras": cameras}
    (cat_dir / "cameras.json").write_text(json.dumps(payload, indent=2, ensure_ascii=False) + "\n")

    # 2. Write lib/core/catalog/camera_data.dart
    dart_dir = ROOT / "lib/core/catalog"
    dart_dir.mkdir(parents=True, exist_ok=True)
    raw_json = json.dumps(payload, ensure_ascii=False).replace("$", "\\$")
    (dart_dir / "camera_data.dart").write_text(
        "// GENERATED BY tool/build_camera_catalog.py — DO NOT EDIT BY HAND.\n"
        f"const Map<String, dynamic> cameraCatalogData = {raw_json};\n"
    )

    # 3. Write docs/heritage/CAMERA_PROVENANCE.md
    doc_dir = ROOT / "docs/heritage"
    doc_dir.mkdir(parents=True, exist_ok=True)
    lines = [
        "# STILL. Photographic Heritage — Camera Provenance & Reference Catalogue",
        "",
        f"Total verified camera bodies: **{len(cameras)}** across 16 manufacturer & format groups.",
        "",
        "> **Honest Attribution Notice:** Manufacturer and camera model names identify historical and aesthetic inspiration only. STILL. is independent, offline-only, and never writes simulated camera models or reference lens apertures into EXIF metadata.",
        "",
        "| Model | Year | Category | Native Format | Mount / Lens | Recommended Lenses | Source |",
        "|---|---|---|---|---|---|---|",
    ]
    for c in cameras:
        lenses_str = ", ".join(c["recommendedLenses"][:3])
        lines.append(
            f"| **{c['modelName']}** (`{c['id']}`) | {c['introYear']} | {c['cameraType']} | {c['filmFormatLabel']} | {c['mountSystem']} | {lenses_str} | [Ref]({c['sourceReference']}) |"
        )
    (doc_dir / "CAMERA_PROVENANCE.md").write_text("\n".join(lines) + "\n")
    print("Wrote assets/catalogs/cameras.json, lib/core/catalog/camera_data.dart, docs/heritage/CAMERA_PROVENANCE.md")


if __name__ == "__main__":
    main()
