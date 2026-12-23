"""Offline coverage for lecture flashcards: every card cites a real chunk of the lecture."""

import io
import json
from dataclasses import replace
from unittest.mock import Mock

import pytest

from ml_core.schemas import Chunk, Flashcard
from services.worker.flashcard_generator import FlashcardGenerationError, generate_flashcards

CHUNKS = [
    Chunk("l3_s001", 7, 3, "A binary search tree keeps smaller keys on the left.", lang="en", topic_id=11),
    Chunk("l3_s002", 7, 3, "ال inorder traversal بيطلع الأرقام مترتبة.", lang="mixed", topic_id=12),
]


@pytest.fixture(autouse=True)
def network_guard(monkeypatch: pytest.MonkeyPatch) -> Mock:
    monkeypatch.setenv("GEMINI_API_KEY", "test-cards-key")
    monkeypatch.delenv("GEMINI_MODEL", raising=False)
    network = Mock(side_effect=AssertionError("Live Gemini calls are not allowed in these tests"))
    monkeypatch.setattr("services.worker.gemini.urllib.request.urlopen", network)
    return network


def _mock_cards(network: Mock, draft: object) -> None:
    parts = [{"text": json.dumps(draft, ensure_ascii=False)}]
    payload = {"candidates": [{"finishReason": "STOP", "content": {"parts": parts}}]}
    network.side_effect = None
    network.return_value = io.BytesIO(json.dumps(payload, ensure_ascii=False).encode("utf-8"))


def test_cards_cite_their_chunk_and_take_its_topic(network_guard: Mock) -> None:
    _mock_cards(
        network_guard,
        {
            "cards": [
                {
                    "front": " Where do smaller keys go? ",
                    "back": "To the left\nof the node.",
                    "chunk_id": "l3_s001",
                },
                {
                    "front": "أنهي traversal بيطلع الأرقام مترتبة؟",
                    "back": "ال inorder.",
                    "chunk_id": "l3_s002",
                },
            ]
        },
    )

    cards = generate_flashcards(CHUNKS, max_cards=8)

    assert cards == [
        Flashcard(7, 3, 1, "Where do smaller keys go?", "To the left of the node.", "l3_s001", 11),
        Flashcard(7, 3, 2, "أنهي traversal بيطلع الأرقام مترتبة؟", "ال inorder.", "l3_s002", 12),
    ]
    body = json.loads(network_guard.call_args.args[0].data)
    sent = json.loads(body["contents"][0]["parts"][0]["text"])
    assert [c["chunk_id"] for c in sent["chunks"]] == ["l3_s001", "l3_s002"] and sent["max_cards"] == 8
    assert body["generationConfig"]["maxOutputTokens"] == 4096
    assert body["generationConfig"]["responseJsonSchema"]["properties"]["cards"]["maxItems"] == 8


def test_cards_without_a_real_chunk_blanks_and_repeats_are_dropped(network_guard: Mock) -> None:
    _mock_cards(
        network_guard,
        {
            "cards": [
                {"front": "Made up", "back": "Not from the lecture", "chunk_id": "l9_s999"},
                {"front": "  ", "back": "x", "chunk_id": "l3_s001"},
                {"front": "BST?", "back": "Smaller keys left.", "chunk_id": "l3_s001"},
                {"front": "bst?", "back": "Again.", "chunk_id": "l3_s001"},
                "not a card",
                {"front": "Inorder?", "back": "Sorted output.", "chunk_id": "l3_s002"},
                {"front": "Third?", "back": "Over the limit.", "chunk_id": "l3_s002"},
            ]
        },
    )

    cards = generate_flashcards(CHUNKS, max_cards=2)

    assert [(c.position, c.front) for c in cards] == [(1, "BST?"), (2, "Inorder?")]


def test_an_empty_deck_is_allowed(network_guard: Mock) -> None:
    _mock_cards(network_guard, {"cards": []})
    assert generate_flashcards(CHUNKS, max_cards=8) == []


@pytest.mark.parametrize("draft", [[], {"points": []}, {"cards": "none"}])
def test_malformed_output_is_rejected(network_guard: Mock, draft: object) -> None:
    _mock_cards(network_guard, draft)
    with pytest.raises(FlashcardGenerationError):
        generate_flashcards(CHUNKS, max_cards=8)


@pytest.mark.parametrize(
    "chunks",
    [
        [],
        [replace(CHUNKS[0], text=" ")],
        [CHUNKS[0], replace(CHUNKS[0], text="again")],
        [CHUNKS[0], replace(CHUNKS[1], lecture_id=4)],
    ],
    ids=["empty", "blank-text", "duplicate-id", "mixed-lectures"],
)
def test_invalid_chunks_fail_without_network(network_guard: Mock, chunks: list[Chunk]) -> None:
    with pytest.raises(FlashcardGenerationError):
        generate_flashcards(chunks, max_cards=8)
    network_guard.assert_not_called()


def test_gemini_errors_become_generation_errors(monkeypatch: pytest.MonkeyPatch) -> None:
    monkeypatch.delenv("GEMINI_API_KEY")
    with pytest.raises(FlashcardGenerationError, match="GEMINI_API_KEY"):
        generate_flashcards(CHUNKS, max_cards=8)
