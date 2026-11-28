#!/usr/bin/env python3
"""Compatibility shim: the former floating GTK window-button overlay is retired."""
from arcos_window_action import main

if __name__ == "__main__":
    raise SystemExit(main())
