"""Gives a copy of 7-Zip's self-extractor the app's icon.

usage: python sfx_icon.py SFX_COPY ICO_FILE

Run it on the bare 7z.sfx module: editing an already packed .exe would drop
the archive appended to it.
"""
import ctypes
import struct
import sys
from ctypes import wintypes

RT_ICON, RT_GROUP_ICON = 3, 14
NEUTRAL = 0

kernel = ctypes.WinDLL("kernel32", use_last_error=True)
kernel.LoadLibraryExW.restype = wintypes.HMODULE
kernel.LoadLibraryExW.argtypes = [wintypes.LPCWSTR, wintypes.HANDLE, wintypes.DWORD]
kernel.BeginUpdateResourceW.restype = wintypes.HANDLE
kernel.BeginUpdateResourceW.argtypes = [wintypes.LPCWSTR, wintypes.BOOL]
kernel.UpdateResourceW.argtypes = [
    wintypes.HANDLE, ctypes.c_void_p, ctypes.c_void_p,
    wintypes.WORD, ctypes.c_char_p, wintypes.DWORD,
]
kernel.EndUpdateResourceW.argtypes = [wintypes.HANDLE, wintypes.BOOL]
kernel.FreeLibrary.argtypes = [wintypes.HMODULE]
NAMES = ctypes.WINFUNCTYPE(wintypes.BOOL, wintypes.HMODULE, ctypes.c_void_p, ctypes.c_void_p, ctypes.c_void_p)
LANGS = ctypes.WINFUNCTYPE(wintypes.BOOL, wintypes.HMODULE, ctypes.c_void_p, ctypes.c_void_p, wintypes.WORD, ctypes.c_void_p)
kernel.EnumResourceNamesW.argtypes = [wintypes.HMODULE, ctypes.c_void_p, NAMES, ctypes.c_void_p]
kernel.EnumResourceLanguagesW.argtypes = [wintypes.HMODULE, ctypes.c_void_p, ctypes.c_void_p, LANGS, ctypes.c_void_p]


def check(ok):
    if not ok:
        raise ctypes.WinError(ctypes.get_last_error())
    return ok


def existing_groups(path):
    """(name, language) of each icon the module already has."""
    module = check(kernel.LoadLibraryExW(path, None, 2))  # as data only
    found = []

    @NAMES
    def name(_, kind, value, __):
        # A small value is a number; anything else points at a string.
        key = value if value < 0x10000 else ctypes.wstring_at(value)

        @LANGS
        def language(_, __, ___, lang, ____):
            found.append((key, lang))
            return True

        kernel.EnumResourceLanguagesW(module, kind, value, language, None)
        return True

    kernel.EnumResourceNamesW(module, RT_GROUP_ICON, name, None)
    kernel.FreeLibrary(module)
    return found


def resource(value):
    if isinstance(value, int):
        return ctypes.c_void_p(value)
    return ctypes.cast(ctypes.create_unicode_buffer(value), ctypes.c_void_p)


def main(target, ico):
    data = open(ico, "rb").read()
    count = struct.unpack_from("<H", data, 4)[0]
    old = existing_groups(target)
    update = check(kernel.BeginUpdateResourceW(target, False))
    for key, lang in old:
        check(kernel.UpdateResourceW(update, resource(RT_GROUP_ICON), resource(key), lang, None, 0))

    group = struct.pack("<HHH", 0, 1, count)
    for i in range(count):
        width, height, colours, _, planes, bits, size, offset = struct.unpack_from("<BBBBHHII", data, 6 + 16 * i)
        number = 201 + i
        image = data[offset : offset + size]
        check(kernel.UpdateResourceW(update, resource(RT_ICON), resource(number), NEUTRAL, image, len(image)))
        group += struct.pack("<BBBBHHIH", width, height, colours, 0, planes, bits, size, number)
    check(kernel.UpdateResourceW(update, resource(RT_GROUP_ICON), resource(1), NEUTRAL, group, len(group)))
    check(kernel.EndUpdateResourceW(update, False))


if __name__ == "__main__":
    main(*sys.argv[1:3])
