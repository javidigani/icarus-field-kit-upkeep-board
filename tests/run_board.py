"""Runs tests/board_test.lua with the Lua inside `lupa` (pip install lupa), on a copy of the mod."""
import glob, os, shutil, tempfile
from lupa.lua54 import LuaRuntime
here = os.path.dirname(os.path.abspath(__file__))
mod = glob.glob(os.path.join(here, "..", "IcarusVanillaPlus_*"))[0]
with tempfile.TemporaryDirectory() as mods:
    copy = os.path.join(mods, "IcarusVanillaPlus_UpkeepBoard")
    shutil.copytree(os.path.join(mod, "Scripts"), os.path.join(copy, "Scripts"))
    for slow in (False, True):
        run = LuaRuntime().eval("function(path, ...) return assert(loadfile(path))(...) end")
        run(os.path.join(here, "board_test.lua"), mods.replace("\\", "/") + "/", slow)
        os.remove(os.path.join(mods, "IcarusVanillaPlus_UpkeepBoard_settings.txt"))
