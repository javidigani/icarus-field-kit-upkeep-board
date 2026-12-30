"""Runs tests/menu_test.lua with the Lua inside `lupa` (pip install lupa)."""
import glob, os
from lupa.lua54 import LuaRuntime
os.chdir(os.path.join(os.path.dirname(os.path.abspath(__file__)), ".."))
mod = glob.glob("IcarusVanillaPlus_*")[0].replace("\\", "/")
run = LuaRuntime().eval("function(path, ...) return assert(loadfile(path))(...) end")
run("tests/menu_test.lua", mod + "/Scripts/", mod + "/menu/")
