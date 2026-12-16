"""The Windows CLI reads keyboard focus through UI Automation (act/focus_win.py)
just before a line that would ask only because focus is unknown.

Found on a real Windows 11 run: `press win`, `type "bloco de notas"` asked
"the focused element is unknown"; answering in the terminal closed the Start
menu and the text went into the terminal. With the live reader the line is
checked against the Start menu's search box instead, and still asks when
focus is in a terminal, a password field or an unnamed button.
"""

import asyncio
import sys

import pytest

from freefall.act.focus_win import TERMINALS, element_from, focused_element
from freefall.config import Config
from freefall.decide import get_decider

from test_brain import make

EDIT, BUTTON, DOCUMENT = 50004, 50000, 50030


def test_named_search_box_is_a_field():
    assert element_from(EDIT, "Pesquisar", False, "SearchHost.exe") == {"role": "field", "title": "Pesquisar"}


def test_unnamed_text_field_and_document_still_count():
    assert element_from(EDIT, "", False, "notepad.exe") == {"role": "field", "title": ""}
    assert element_from(DOCUMENT, "", False, "winword.exe") == {"role": "document", "title": ""}


@pytest.mark.parametrize(
    "args",
    [
        (EDIT, "Senha", True, "chrome.exe"),  # password field
        (EDIT, "", False, "WindowsTerminal.exe"),  # a terminal runs typed commands
        (DOCUMENT, "PowerShell", False, "powershell.exe"),
        (BUTTON, "", False, "explorer.exe"),  # Space would press an unnamed button
    ],
)
def test_reader_names_nothing_where_the_gate_must_keep_asking(args):
    assert element_from(*args) is None


def test_terminal_list_is_lowercase():
    assert all(t == t.lower() for t in TERMINALS)


@pytest.mark.skipif(sys.platform == "win32", reason="off Windows the reader is a no-op")
def test_reader_is_a_no_op_off_windows():
    assert focused_element() is None


def _brain(script, focus):
    asked = []

    async def confirm(cmd, verdict):
        asked.append(cmd.raw)
        return False

    brain, provider, backend, _ = make(
        script, decider=get_decider("local", Config()), dry_run=False, app_response_timeout_s=0.01, max_turns=1
    )
    brain.gate.live = True
    brain.gate.confirm = confirm
    brain.live_focus = lambda: focus
    return brain, backend, asked


def test_typing_into_a_named_search_box_does_not_ask():
    brain, backend, asked = _brain('type "bloco de notas"\ndone "x"\n', {"role": "field", "title": "Pesquisar"})
    asyncio.run(brain.run("abra o bloco de notas"))
    assert asked == []
    assert backend.posted, "the text was not typed"


def test_unknown_focus_still_asks():
    brain, backend, asked = _brain('type "bloco de notas"\ndone "x"\n', None)
    asyncio.run(brain.run("abra o bloco de notas"))
    assert asked == ['type "bloco de notas"']
    assert backend.posted == []


def test_a_risky_focused_button_still_asks():
    brain, backend, asked = _brain('press return\ndone "x"\n', {"role": "button", "title": "Delete selected"})
    asyncio.run(brain.run("tidy up"))
    assert asked == ["press return"]
    assert backend.posted == []


def test_dry_run_never_reads_focus():
    read = []
    brain, provider, backend, _ = make('type "bloco de notas"\ndone "x"\n', decider=get_decider("local", Config()))
    brain.live_focus = lambda: read.append(1) or {"role": "field", "title": "x"}
    asyncio.run(brain.run("abra o bloco de notas"))
    assert read == []
