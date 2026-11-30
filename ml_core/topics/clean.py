"""Cleaning pipeline for lecture text chunks (Issues #26 & #27, #53).

Executes an 8-step cleaning sequence recording before/after metrics via CleaningLog.
"""

import json
import logging
import re
from collections import Counter
from dataclasses import replace
from pathlib import Path
from typing import Any

from datasketch import MinHash

from ml_core.cleaning_log import CleaningLog
from ml_core.schemas import Chunk, Lang
from ml_core.text_normalize import normalize_for_training

LOGGER = logging.getLogger(__name__)

URL_PATTERN = re.compile(r"https?://\S+|www\.\S+", re.IGNORECASE)
EMAIL_PATTERN = re.compile(r"\b[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}\b")
PAGE_NUM_PATTERN = re.compile(r"^(?:page\s*)?\d+(?:\s*(?:of|/)\s*\d+)?$|^-\s*\d+\s*-$|^\d+$", re.IGNORECASE)
COPYRIGHT_PATTERN = re.compile(r"©|copyright|all rights reserved|confidential", re.IGNORECASE)
DANGLING_CONNECTIVE_PATTERN = re.compile(
    r"^(?:slides\s+available\s+at|visit|website|contact|email|available\s+at|link)[\s:]*$",
    re.IGNORECASE,
)
ARABIC_LETTER_PATTERN = re.compile(r"[\u0621-\u064A]")
LATIN_LETTER_PATTERN = re.compile(r"[a-zA-Z]")


def _remove_repeating_headers(chunks: list[Chunk], max_repeat_ratio: float) -> list[Chunk]:
    """Step 1: Remove lines that repeat on more than max_repeat_ratio of lecture slides."""
    by_lecture: dict[int, list[Chunk]] = {}
    for c in chunks:
        by_lecture.setdefault(c.lecture_id, []).append(c)

    cleaned_chunks: list[Chunk] = []
    for lecture_chunks in by_lecture.values():
        total_slides = len(lecture_chunks)
        line_slide_counts: Counter[str] = Counter()

        for c in lecture_chunks:
            slide_unique_lines = {line.strip() for line in c.text.split("\n") if line.strip()}
            for line in slide_unique_lines:
                line_slide_counts[line] += 1

        frequent_lines = {
            line
            for line, count in line_slide_counts.items()
            if total_slides > 1 and (count / total_slides) > max_repeat_ratio
        }

        for c in lecture_chunks:
            lines = [line.strip() for line in c.text.split("\n")]
            filtered = [line for line in lines if line and line not in frequent_lines]
            new_text = "\n".join(filtered).strip()
            cleaned_chunks.append(replace(c, text=new_text))

    return cleaned_chunks


def _clean_metadata_line(line: str) -> str:
    """Removes URLs, emails, and determines if line is metadata."""
    trimmed = line.strip()
    if not trimmed:
        return ""
    if COPYRIGHT_PATTERN.search(trimmed) or PAGE_NUM_PATTERN.match(trimmed):
        return ""

    without_urls = URL_PATTERN.sub("", trimmed)
    without_emails = EMAIL_PATTERN.sub("", without_urls)
    clean_line = re.sub(r"\s+", " ", without_emails).strip()
    if PAGE_NUM_PATTERN.match(clean_line) or DANGLING_CONNECTIVE_PATTERN.match(clean_line):
        return ""
    return clean_line


def _remove_metadata(chunks: list[Chunk]) -> list[Chunk]:
    """Step 2: Drop standalone page numbers, URLs, emails, and copyright notices."""
    cleaned: list[Chunk] = []
    for c in chunks:
        lines = [_clean_metadata_line(line) for line in c.text.split("\n")]
        valid_lines = [line for line in lines if line]
        cleaned.append(replace(c, text="\n".join(valid_lines).strip()))
    return cleaned


def _is_valid_letter_line(line: str, min_letter_ratio: float) -> bool:
    """Check if non-whitespace characters contain sufficient valid letters."""
    non_ws = [ch for ch in line if not ch.isspace()]
    if not non_ws:
        return False
    arabic_count = len(ARABIC_LETTER_PATTERN.findall(line))
    latin_count = len(LATIN_LETTER_PATTERN.findall(line))
    letter_count = arabic_count + latin_count
    return (letter_count / len(non_ws)) >= min_letter_ratio


def _remove_ocr_garbage(chunks: list[Chunk], min_letter_ratio: float) -> list[Chunk]:
    """Step 3: Drop OCR garbage lines with < min_letter_ratio valid letters."""
    cleaned: list[Chunk] = []
    for c in chunks:
        lines = [line.strip() for line in c.text.split("\n") if line.strip()]
        valid_lines = [line for line in lines if _is_valid_letter_line(line, min_letter_ratio)]
        cleaned.append(replace(c, text="\n".join(valid_lines).strip()))
    return cleaned


def _normalize_chunks(chunks: list[Chunk]) -> list[Chunk]:
    """Step 4: Normalize Arabic and Latin text using shared normalize_for_training."""
    return [replace(c, text=normalize_for_training(c.text)) for c in chunks]


ACADEMIC_TITLE_PATTERN = re.compile(
    r"(?<!\w)(?P<title>"
    r"(?:[أا]\.\s*د\."
    r"|(?:ال)?[أا]ستاذ\s+(?:ال)?دكتور(?!\w)"
    r"|(?:ال)?[أا]ستاذ(?!\w)"
    r"|(?:ال)?دكتور(?!\w)"
    r"|(?:ال)?مهندس(?!\w)"
    r"|د\.|م\."
    r"|prof\.?\s*dr[\.\-]?"
    r"|dr[\.\-]|prof[\.\-]|eng[\.\-]|dr(?!\w)|prof(?!\w)|eng(?!\w))"
    r")[^\S\n]*",
    re.IGNORECASE,
)
NAME_WORD_PATTERN = re.compile(r"^[a-zA-Z\u0621-\u064A]+(?:-[a-zA-Z\u0621-\u064A]+)?$")
_RAW_NON_NAME_STOPWORDS = {
    "is",
    "was",
    "are",
    "were",
    "be",
    "been",
    "being",
    "the",
    "a",
    "an",
    "that",
    "this",
    "these",
    "those",
    "it",
    "its",
    "he",
    "she",
    "they",
    "we",
    "you",
    "i",
    "in",
    "on",
    "at",
    "to",
    "for",
    "from",
    "by",
    "with",
    "without",
    "into",
    "onto",
    "upon",
    "about",
    "above",
    "below",
    "between",
    "through",
    "during",
    "under",
    "over",
    "and",
    "or",
    "but",
    "not",
    "no",
    "nor",
    "so",
    "as",
    "if",
    "of",
    "who",
    "whom",
    "whose",
    "which",
    "what",
    "when",
    "where",
    "why",
    "how",
    "has",
    "have",
    "had",
    "do",
    "does",
    "did",
    "can",
    "could",
    "should",
    "would",
    "may",
    "might",
    "must",
    "will",
    "shall",
    "grading",
    "contact",
    "email",
    "office",
    "hours",
    "exam",
    "midterm",
    "final",
    "quiz",
    "labs",
    "lab",
    "project",
    "lecture",
    "lectures",
    "course",
    "courses",
    "syllabus",
    "memory",
    "cache",
    "hierarchy",
    "system",
    "systems",
    "security",
    "scheme",
    "immediately",
    "said",
    "says",
    "say",
    "explained",
    "explains",
    "explain",
    "teaches",
    "teach",
    "taught",
    "wrote",
    "writes",
    "write",
    "written",
    "spoke",
    "speaks",
    "speak",
    "told",
    "tells",
    "tell",
    "asked",
    "asks",
    "ask",
    "answered",
    "answers",
    "answer",
    "discussed",
    "discusses",
    "discuss",
    "presented",
    "presents",
    "present",
    "introduced",
    "introduces",
    "introduce",
    "covered",
    "covers",
    "cover",
    "mentioned",
    "mentions",
    "mention",
    "noted",
    "notes",
    "note",
    "stated",
    "states",
    "state",
    "showed",
    "shows",
    "show",
    "shown",
    "gave",
    "gives",
    "give",
    "given",
    "made",
    "makes",
    "make",
    "used",
    "uses",
    "use",
    "using",
    "worked",
    "works",
    "work",
    "published",
    "developed",
    "created",
    "designed",
    "proposed",
    "proved",
    "defined",
    "described",
    "demonstrated",
    "suggested",
    "argued",
    "found",
    "built",
    "implemented",
    "added",
    "adds",
    "add",
    "means",
    "mean",
    "stands",
    "refers",
    "indicates",
    "requires",
    "needs",
    "holds",
    "runs",
    "starts",
    "begins",
    "ends",
    "abbreviation",
    "word",
    "title",
    "name",
    "itself",
    "called",
    "available",
    "before",
    "after",
    "today",
    "tomorrow",
    "yesterday",
    "now",
    "later",
    "here",
    "there",
    "also",
    "في",
    "من",
    "إلى",
    "على",
    "عن",
    "مع",
    "عند",
    "بعد",
    "قبل",
    "خلال",
    "حول",
    "بين",
    "تحت",
    "فوق",
    "هذا",
    "هذه",
    "هؤلاء",
    "ذلك",
    "تلك",
    "هو",
    "هي",
    "هم",
    "هن",
    "أنا",
    "نحن",
    "أنت",
    "أن",
    "إن",
    "لأن",
    "كان",
    "كانت",
    "يكون",
    "تكون",
    "ليس",
    "ليست",
    "ما",
    "لا",
    "لم",
    "لن",
    "لو",
    "إذا",
    "أو",
    "و",
    "ثم",
    "بل",
    "لكن",
    "حيث",
    "كل",
    "جميع",
    "بعض",
    "غير",
    "نفس",
    "مثل",
    "هنا",
    "هناك",
    "اليوم",
    "أمس",
    "غدا",
    "قال",
    "قالت",
    "يقول",
    "تقول",
    "قالوا",
    "شرح",
    "شرحت",
    "يشرح",
    "تشرح",
    "بيشرح",
    "هيشرح",
    "ذكر",
    "ذكرت",
    "يذكر",
    "وضح",
    "وضحت",
    "يوضح",
    "أوضح",
    "أوضحت",
    "يقدم",
    "تقدم",
    "يقدمها",
    "تقدمها",
    "درس",
    "يدرس",
    "تدرس",
    "يدرسها",
    "كتب",
    "كتبت",
    "يكتب",
    "عرف",
    "يعرف",
    "اتكلم",
    "يتكلم",
    "تكلم",
    "ناقش",
    "يناقش",
    "سأل",
    "يسأل",
    "أجاب",
    "يجيب",
    "أضاف",
    "يضيف",
    "أكد",
    "يؤكد",
    "أشار",
    "يشير",
    "نبه",
    "ينبه",
    "طلب",
    "يطلب",
    "حدد",
    "يحدد",
    "عمل",
    "يعمل",
    "وضع",
    "يضع",
    "بدأ",
    "يبدأ",
    "انتهى",
    "ينتهي",
    "أعطى",
    "يعطي",
    "حاضر",
    "يحاضر",
    "حضر",
    "يحضر",
    "معيد",
    "معيدة",
    "أستاذ",
    "دكتور",
    "مهندس",
    "محاضر",
    "المادة",
    "المحاضرة",
    "المعمل",
    "القاعة",
    "المدرج",
    "الذاكرة",
    "الكاش",
    "الذكاء",
    "البيانات",
    "سريع",
    "بإشراف",
    "إشراف",
    "تقديم",
    "إعداد",
    "تأليف",
    "الأستاذ",
    "الدكتور",
    "المهندس",
    "مدرج",
    "قاعة",
    "معمل",
}
NON_NAME_STOPWORDS = frozenset(normalize_for_training(w).lower() for w in _RAW_NON_NAME_STOPWORDS)
PRE_DETERMINERS = {"the", "a", "an", "your", "my", "our", "their", "his", "her", "this", "that"}
NAME_PARTICLES = {"al", "el", "bin", "ibn", "de", "van", "von", "la", "da", "del", "di"}
COMPOUND_FIRST_AR = {
    "عبد",
    "ابو",
    "بن",
    "ابن",
    "علاء",
    "صلاح",
    "نور",
    "سيف",
    "شمس",
    "بدر",
    "جمال",
    "كمال",
    "عماد",
    "ناصر",
    "حسام",
    "زين",
    "تقي",
    "محيي",
}
ARABIC_DEFINITE_SURNAMES = {
    "المصري",
    "الشريف",
    "السيد",
    "الشيخ",
    "البنا",
    "النجار",
    "الحداد",
    "العربي",
    "الشناوي",
    "الشربيني",
    "البدوي",
    "الخولي",
    "العوضي",
    "الدين",
    "الله",
    "الرحمن",
    "العزيز",
    "الكريم",
    "الحميد",
    "المجيد",
    "المنعم",
    "اللطيف",
    "الفتاح",
    "الرازق",
    "القادر",
}
LATIN_NON_NAME_SUFFIXES = (
    "ing",
    "tion",
    "sion",
    "ment",
    "ness",
    "ize",
    "ise",
    "ify",
    "able",
    "ible",
    "ated",
    "ating",
    "eaches",
    "lained",
    "lains",
)


def _should_stop_name_token(token: str, norm_token: str, words: list[str]) -> bool:
    """Return True when a candidate token cannot continue a professor name."""
    if norm_token in NON_NAME_STOPWORDS:
        return True
    if not words:
        return False
    if words[0][0].isupper() and LATIN_LETTER_PATTERN.match(token[0]) and token[0].islower():
        if norm_token not in NAME_PARTICLES:
            return True
    if LATIN_LETTER_PATTERN.match(norm_token[0]) and norm_token.endswith(LATIN_NON_NAME_SUFFIXES):
        return True
    if norm_token.startswith("ال"):
        prev_norm = normalize_for_training(words[-1]).lower()
        if prev_norm not in COMPOUND_FIRST_AR and norm_token not in ARABIC_DEFINITE_SURNAMES:
            return True
    return False


def _extract_name_tokens(remainder: str) -> tuple[list[str], int]:
    """Collect 1-2 (or 3 for compound Arabic names) contiguous name tokens after a title."""
    words: list[str] = []
    pos = 0
    max_words = 2
    while pos < len(remainder) and len(words) < max_words:
        m = re.match(r"^[^\S\n]*([^\s\n,;:|/\-—\(\)\[\]\<\>]+)", remainder[pos:])
        if not m:
            break
        token = m.group(1).rstrip(".,;:!?")
        if not token or not NAME_WORD_PATTERN.match(token):
            break
        norm_token = normalize_for_training(token).lower()
        if _should_stop_name_token(token, norm_token, words):
            break
        words.append(token)
        pos += m.end()
        if len(words) == 1 and norm_token in (COMPOUND_FIRST_AR | NAME_PARTICLES):
            max_words = 3
        elif len(words) == 2 and norm_token in {"الدين", "الله", "الرحمن"}:
            max_words = 3
    return words, pos


def anonymize_text(text: str, name_map: dict[str, str]) -> str:
    """Detect professor/instructor names following English/Arabic titles and replace with P1, P2..."""
    result: list[str] = []
    last_end = 0
    for match in ACADEMIC_TITLE_PATTERN.finditer(text):
        if match.start() < last_end:
            continue
        prefix = text[: match.start()].rstrip()
        prev_word = prefix.split()[-1].lower() if prefix.split() else ""
        if prev_word in PRE_DETERMINERS:
            result.append(text[last_end : match.end()])
            last_end = match.end()
            continue
        words, pos = _extract_name_tokens(text[match.end() :])
        if not words:
            result.append(text[last_end : match.end()])
            last_end = match.end()
            continue
        norm_key = normalize_for_training(" ".join(words)).lower()
        if norm_key not in name_map:
            name_map[norm_key] = f"P{len(name_map) + 1}"
        result.append(text[last_end : match.start()])
        result.append(name_map[norm_key])
        last_end = match.end() + pos
    result.append(text[last_end:])
    return "".join(result)


def _load_professor_mapping(path_obj: Path) -> dict[str, str]:
    """Load persisted professor name -> P-id mapping, failing loudly on unreadable or invalid JSON."""
    if not path_obj.exists():
        return {}
    with path_obj.open("r", encoding="utf-8") as f:
        loaded = json.load(f)
    if not isinstance(loaded, dict) or not all(
        isinstance(k, str) and isinstance(v, str) for k, v in loaded.items()
    ):
        raise ValueError(f"Invalid professor mapping format in {path_obj}; expected dict[str, str].")
    return dict(loaded)


def anonymize_names(
    chunks: list[Chunk],
    mapping_path: str | Path | None = None,
    name_map: dict[str, str] | None = None,
) -> list[Chunk]:
    """Step 5: Detect professor names following English/Arabic titles and replace with P1, P2..."""
    path_obj = Path(mapping_path) if mapping_path else None
    active_map = _load_professor_mapping(path_obj) if path_obj is not None else {}
    if name_map is not None:
        active_map.update(name_map)

    cleaned = [replace(c, text=anonymize_text(c.text, active_map)) for c in chunks]
    if path_obj is not None:
        path_obj.parent.mkdir(parents=True, exist_ok=True)
        with path_obj.open("w", encoding="utf-8") as f:
            json.dump(active_map, f, indent=2, ensure_ascii=False)
    if name_map is not None:
        name_map.update(active_map)
    return cleaned


def _filter_short_chunks(chunks: list[Chunk], min_words: int) -> list[Chunk]:
    """Step 5: Drop chunks with fewer than min_words."""
    return [c for c in chunks if len(c.text.split()) >= min_words]


def _build_minhash(text: str, num_perm: int = 64) -> MinHash:
    """Builds a MinHash representation for near-duplicate comparison."""
    m = MinHash(num_perm=num_perm)
    words = text.split()
    for w in words:
        m.update(w.encode("utf-8"))
    return m


def _deduplicate_chunks(chunks: list[Chunk], similarity_threshold: float) -> list[Chunk]:
    """Step 6: Drop exact duplicates and near-duplicates above similarity threshold."""
    unique_chunks: list[Chunk] = []
    seen_exact_texts: set[str] = set()
    seen_hashes: list[MinHash] = []

    for c in chunks:
        if c.text in seen_exact_texts:
            continue

        mh = _build_minhash(c.text)
        is_near_dup = any(mh.jaccard(prev_mh) >= similarity_threshold for prev_mh in seen_hashes)
        if is_near_dup:
            continue

        seen_exact_texts.add(c.text)
        seen_hashes.append(mh)
        unique_chunks.append(c)

    return unique_chunks


def assert_zero_lecture_overlap(records: Any) -> None:
    """Assert train/val/test lecture_ids are strictly disjoint across all splits."""
    rows = records.to_dict("records") if hasattr(records, "to_dict") else list(records)
    by_split: dict[str, set[int]] = {"train": set(), "val": set(), "test": set()}
    for row in rows:
        split = str(row["split"])
        if split in by_split:
            by_split[split].add(int(row["lecture_id"]))

    for s1, s2 in [("train", "val"), ("train", "test"), ("val", "test")]:
        overlap = by_split[s1] & by_split[s2]
        if overlap:
            raise AssertionError(
                f"Lecture-level data leakage detected between '{s1}' and '{s2}': {sorted(overlap)}"
            )


def find_cross_split_duplicates(records: Any, similarity_threshold: float = 0.90) -> list[dict[str, Any]]:
    """Detect exact text hashes or >=similarity_threshold MinHash duplicates shared across splits."""
    rows = records.to_dict("records") if hasattr(records, "to_dict") else list(records)
    prepared: list[tuple[str, int, str, str, MinHash]] = []
    for row in rows:
        norm = normalize_for_training(str(row["text"]))
        prepared.append(
            (
                str(row["chunk_id"]),
                int(row["lecture_id"]),
                str(row["split"]),
                norm,
                _build_minhash(norm),
            )
        )

    collisions: list[dict[str, Any]] = []
    for i, (cid1, lec1, sp1, txt1, mh1) in enumerate(prepared):
        for cid2, lec2, sp2, txt2, mh2 in prepared[i + 1 :]:
            if sp1 == sp2:
                continue
            is_exact = txt1 == txt2
            sim = 1.0 if is_exact else float(mh1.jaccard(mh2))
            if is_exact or sim >= similarity_threshold:
                collisions.append(
                    {
                        "chunk_a": cid1,
                        "lecture_a": lec1,
                        "split_a": sp1,
                        "chunk_b": cid2,
                        "lecture_b": lec2,
                        "split_b": sp2,
                        "exact": is_exact,
                        "jaccard": round(sim, 4),
                    }
                )
    return collisions


def assert_zero_cross_split_duplicates(records: Any, similarity_threshold: float = 0.90) -> None:
    """Fail loudly if any exact or near-duplicate chunk leaks across splits."""
    collisions = find_cross_split_duplicates(records, similarity_threshold=similarity_threshold)
    if collisions:
        sample = collisions[:5]
        raise AssertionError(f"Cross-split duplicate leakage detected ({len(collisions)} pairs): {sample}")


def _detect_language(text: str) -> Lang:
    """Step 7 helper: Classifies text language as 'ar', 'en', or 'mixed'."""
    arabic_count = len(ARABIC_LETTER_PATTERN.findall(text))
    latin_count = len(LATIN_LETTER_PATTERN.findall(text))
    total_letters = arabic_count + latin_count

    if total_letters == 0 or arabic_count / total_letters >= 0.85:
        return "ar"
    if latin_count / total_letters >= 0.85:
        return "en"
    return "mixed"


def _tag_language(chunks: list[Chunk]) -> list[Chunk]:
    """Step 8: Tag language on every remaining chunk."""
    return [replace(c, lang=_detect_language(c.text)) for c in chunks]


def clean_chunks(chunks: list[Chunk], settings: dict[str, Any] | None = None) -> list[Chunk]:
    """Clean lecture text chunks executing the 8-step pipeline with audit logging."""
    cfg = settings or {}
    header_ratio = float(cfg.get("header_repeat_ratio", 0.5))
    min_letter_ratio = float(cfg.get("min_letter_ratio", 0.5))
    min_words = int(cfg.get("min_words", 5))
    sim_threshold = float(cfg.get("similarity_threshold", 0.90))

    log = cfg.get("cleaning_log")
    if log is None:
        log = CleaningLog("topics")
        cfg["cleaning_log"] = log

    # Step 1: Remove repeating headers/footers
    s1 = _remove_repeating_headers(chunks, header_ratio)
    log.step("remove_repeating_headers", chunks, s1, f"drop lines repeating >{header_ratio:.0%}")

    # Step 2: Remove metadata (page numbers, URLs, emails, copyright)
    s2 = _remove_metadata(s1)
    log.step("remove_metadata", s1, s2, "drop page numbers, URLs, emails, and copyright")

    # Step 3: Remove OCR garbage lines
    s3 = _remove_ocr_garbage(s2, min_letter_ratio)
    log.step("remove_ocr_garbage", s2, s3, f"drop lines with <{min_letter_ratio:.0%} valid letters")

    # Step 4: Normalize text
    s4 = _normalize_chunks(s3)
    log.step("normalize_for_training", s3, s4, "apply shared Arabic/Latin normalization")

    # Step 5: Anonymize professor names (in-memory unless caller/script passes professor_mapping_path)
    mapping_path = cfg.get("professor_mapping_path")
    name_map = cfg.get("professor_name_map")
    s5 = anonymize_names(s4, mapping_path=mapping_path, name_map=name_map)
    log.step("anonymize_names", s4, s5, "anonymize instructor names with P1, P2...")

    # Step 6: Filter short chunks
    s6 = _filter_short_chunks(s5, min_words)
    log.step("filter_short_chunks", s5, s6, f"drop chunks with <{min_words} words")

    # Step 7: Deduplicate exact and near-duplicates
    s7 = _deduplicate_chunks(s6, sim_threshold)
    log.step("deduplicate_chunks", s6, s7, f"drop duplicates with >={sim_threshold:.0%} similarity")

    # Step 8: Language tagging
    s8 = _tag_language(s7)
    log.step("tag_language", s7, s8, "tag language as ar, en, or mixed")

    return s8
