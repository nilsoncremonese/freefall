"""The element with keyboard focus on Windows, read through UI Automation.

The terminal CLI has no client to report focus (the Windows app's client reads
it the same way, clients/windows/src/uia.rs). Without it the safety gate asks
before every Space or Return and every typed text with a space in it, and
answering in the terminal takes focus away from the app being driven.

`focused_element()` is read just before such a line runs, after the lines
before it have run, so it names what the keys will reach. It returns None
(the gate keeps asking) when focus is in a terminal (typed text there runs as
commands), in a password field, on an unnamed element other than a text field
or document, or when anything fails.

ctypes only: raw COM vtable calls, no new dependency.
"""

from __future__ import annotations

import ctypes
import os
import sys
from ctypes import wintypes

# UIA_*ControlTypeId -> the role names the gate and the Windows client use.
_ROLES = {
    50000: "button",
    50031: "button",  # split button
    50004: "field",  # edit
    50030: "document",
    50005: "link",
    50019: "tab",
    50011: "menuitem",
    50029: "cell",
    50007: "row",
    50024: "row",
    50002: "checkbox",
    50013: "radio",
    50003: "combobox",
    50015: "slider",
    50016: "slider",
    50020: "text",
    50006: "image",
    50032: "window",
}
# Roles where an unnamed element is still fine to type into: the keys add text.
_TEXT_ROLES = {"field", "document", "combobox"}

# Processes whose focused window is a command line: typed text and Return run
# commands there, so the gate always asks.
TERMINALS = {
    "windowsterminal.exe",
    "openconsole.exe",
    "conhost.exe",
    "cmd.exe",
    "powershell.exe",
    "powershell_ise.exe",
    "pwsh.exe",
    "wsl.exe",
    "wslhost.exe",
    "bash.exe",
    "mintty.exe",
    "alacritty.exe",
    "wezterm-gui.exe",
    "putty.exe",
}

_CLSID_CUIAutomation = "{FF48DBA4-60EF-4201-AA87-54103EEF594E}"
_IID_IUIAutomation = "{30CBE57D-D9D0-452A-AB13-7AC5AC4825EE}"

# Vtable slots (UIAutomationClient.h): IUnknown takes 0-2.
_RELEASE = 2
_GET_FOCUSED_ELEMENT = 8  # IUIAutomation
_PROCESS_ID = 20  # IUIAutomationElement get_CurrentProcessId
_CONTROL_TYPE = 21
_NAME = 23
_IS_PASSWORD = 35

# What the last read saw, for the run log when it names nothing (a terminal,
# a password field, an unnamed button, an error). Never the field's text.
last_seen = ""


def element_from(control_type: int, name: str, is_password: bool, process: str) -> dict | None:
    """The gate's element dict for a focused UIA element, or None when the
    gate should keep asking. Pure, so it is tested on every platform."""
    if is_password or process.lower() in TERMINALS:
        return None
    role = _ROLES.get(control_type, "group")
    name = " ".join(name.split())[:200]
    if not name and role not in _TEXT_ROLES:
        return None
    return {"role": role, "title": name}


def _method(obj: ctypes.c_void_p, index: int, *argtypes):
    vtbl = ctypes.cast(obj, ctypes.POINTER(ctypes.POINTER(ctypes.c_void_p))).contents
    return ctypes.WINFUNCTYPE(ctypes.HRESULT, ctypes.c_void_p, *argtypes)(vtbl[index])


def _release(obj: ctypes.c_void_p) -> None:
    if obj:
        vtbl = ctypes.cast(obj, ctypes.POINTER(ctypes.POINTER(ctypes.c_void_p))).contents
        ctypes.WINFUNCTYPE(ctypes.c_ulong, ctypes.c_void_p)(vtbl[_RELEASE])(obj)


def _process_name(pid: int) -> str:
    kernel32 = ctypes.WinDLL("kernel32", use_last_error=True)
    kernel32.OpenProcess.restype = wintypes.HANDLE
    kernel32.OpenProcess.argtypes = [wintypes.DWORD, wintypes.BOOL, wintypes.DWORD]
    handle = kernel32.OpenProcess(0x1000, False, pid)  # PROCESS_QUERY_LIMITED_INFORMATION
    if not handle:
        return ""
    try:
        buf = ctypes.create_unicode_buffer(1024)
        size = wintypes.DWORD(len(buf))
        if not kernel32.QueryFullProcessImageNameW(handle, 0, buf, ctypes.byref(size)):
            return ""
        return os.path.basename(buf.value)
    finally:
        kernel32.CloseHandle(handle)


def focused_element() -> dict | None:
    """The focused element as {role, title}, or None (see the module doc)."""
    global last_seen
    last_seen = ""
    if sys.platform != "win32":
        return None
    ole32 = ctypes.OleDLL("ole32")
    oleaut32 = ctypes.WinDLL("oleaut32")
    oleaut32.SysFreeString.argtypes = [ctypes.c_void_p]
    try:
        ole32.CoInitializeEx(None, 0x0)  # COINIT_MULTITHREADED; S_FALSE if already
    except OSError:
        pass  # RPC_E_CHANGED_MODE: the thread already has COM, in another mode

    clsid, iid = ctypes.create_string_buffer(16), ctypes.create_string_buffer(16)
    automation, element = ctypes.c_void_p(), ctypes.c_void_p()
    try:
        ole32.CLSIDFromString(_CLSID_CUIAutomation, clsid)
        ole32.CLSIDFromString(_IID_IUIAutomation, iid)
        ole32.CoCreateInstance(clsid, None, 1, iid, ctypes.byref(automation))  # CLSCTX_INPROC_SERVER
        _method(automation, _GET_FOCUSED_ELEMENT, ctypes.POINTER(ctypes.c_void_p))(automation, ctypes.byref(element))
        if not element:
            return None
        pid, control_type, password = ctypes.c_int(), ctypes.c_int(), wintypes.BOOL()
        name = ctypes.c_void_p()
        _method(element, _PROCESS_ID, ctypes.POINTER(ctypes.c_int))(element, ctypes.byref(pid))
        _method(element, _CONTROL_TYPE, ctypes.POINTER(ctypes.c_int))(element, ctypes.byref(control_type))
        _method(element, _IS_PASSWORD, ctypes.POINTER(wintypes.BOOL))(element, ctypes.byref(password))
        _method(element, _NAME, ctypes.POINTER(ctypes.c_void_p))(element, ctypes.byref(name))
        try:
            text = ctypes.wstring_at(name.value) if name.value else ""
        finally:
            if name.value:
                oleaut32.SysFreeString(name)
        process = _process_name(pid.value)
        last_seen = f"{_ROLES.get(control_type.value, 'group')} in {process or 'unknown process'}" + (
            " (password)" if password.value else ""
        )
        if pid.value == os.getpid():
            return None
        return element_from(control_type.value, text, bool(password.value), process)
    except OSError as exc:
        last_seen = f"UI Automation error: {exc}"
        return None
    finally:
        _release(element)
        _release(automation)
