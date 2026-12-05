#!/usr/bin/env python3
"""Run the identical verified desktop driver with only the Windows audio player replaced."""
import os
import pathlib
import runpy
import sys

assert os.name == "nt"
root=pathlib.Path(__file__).resolve().parent
driver=runpy.run_path(str(root/"video-media-desktop-v0109.py"))
player=runpy.run_path(str(root/"speech-windows-player.py"))
report=pathlib.Path(sys.argv[sys.argv.index("--output")+1]).resolve()
driver["main"].__globals__["speech_module"]["playback"]=lambda path: player["playback"](path,report)
driver["main"]()
