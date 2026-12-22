"""Colours, fonts and widget styles."""
from tkinter import ttk

BACKGROUND = "#101010"
SURFACE = "#191919"
RAISED = "#2a2a2a"
BORDER = "#383838"
TEXT = "#efefef"
MUTED = "#a6a6a6"

# This pair was checked for colour-blind safety and contrast against SURFACE
BLUE = "#338ced"
ORANGE = "#e76624"
ACCENT = "#1f6fc4"  # darker blue, so white text on it is readable
DANGER = "#f08080"

FONT = ("Arial", 14)
SMALL = ("Arial", 12)
BOLD = ("Arial", 14, "bold")
TITLE = ("Arial", 26, "bold")
NUMBER = ("Arial", 24, "bold")


def apply(root):
    root.configure(bg=BACKGROUND)
    # The drop-down part of a combobox is an old-style widget, styled separately
    for option, value in (("background", RAISED), ("foreground", TEXT),
                          ("selectBackground", ACCENT), ("selectForeground", "white"),
                          ("font", "Arial 14")):
        root.option_add(f"*TCombobox*Listbox.{option}", value)

    style = ttk.Style(root)
    style.theme_use("clam")  # the native macOS theme ignores custom colours
    style.configure(".", background=BACKGROUND, foreground=TEXT, font=FONT,
                    bordercolor=BORDER, lightcolor=BORDER, darkcolor=BORDER,
                    troughcolor=SURFACE, focuscolor=BLUE)
    style.configure("Card.TFrame", background=SURFACE)
    style.configure("TLabel", background=BACKGROUND, foreground=TEXT)
    style.configure("Title.TLabel", font=TITLE)
    style.configure("Muted.TLabel", foreground=MUTED)
    style.configure("Error.TLabel", foreground=DANGER)
    style.configure("Card.TLabel", background=SURFACE)
    style.configure("CardTitle.TLabel", background=SURFACE, font=BOLD)
    style.configure("CardMuted.TLabel", background=SURFACE, foreground=MUTED)
    style.configure("Number.TLabel", background=SURFACE, font=NUMBER)

    def button(name, normal, hover, **options):
        style.configure(name, background=normal, foreground=TEXT, padding=(14, 8),
                        relief="flat", bordercolor=normal, lightcolor=normal,
                        darkcolor=normal, **options)
        style.map(name, background=[("disabled", SURFACE), ("active", hover)],
                  foreground=[("disabled", "#707070")],
                  bordercolor=[("focus", TEXT)])

    button("TButton", RAISED, BORDER)
    button("Accent.TButton", ACCENT, "#195ba1")
    button("Nav.TButton", SURFACE, RAISED, anchor="w")
    button("Current.Nav.TButton", RAISED, BORDER, anchor="w")

    for name in ("TEntry", "TCombobox"):
        style.configure(name, fieldbackground=RAISED, foreground=TEXT, insertcolor=TEXT,
                        background=RAISED, arrowcolor=TEXT, padding=7,
                        selectbackground=ACCENT, selectforeground="white")
        style.map(name, bordercolor=[("focus", BLUE)], lightcolor=[("focus", BLUE)],
                  fieldbackground=[("readonly", RAISED)], foreground=[("readonly", TEXT)],
                  selectbackground=[("readonly", RAISED)],
                  selectforeground=[("readonly", TEXT)])

    style.configure("Treeview", background=SURFACE, fieldbackground=SURFACE,
                    foreground=TEXT, rowheight=32, borderwidth=0)
    style.map("Treeview", background=[("selected", ACCENT)],
              foreground=[("selected", "white")])
    style.configure("Treeview.Heading", background=RAISED, foreground=TEXT, font=BOLD,
                    padding=8, relief="flat")
    style.map("Treeview.Heading", background=[("active", BORDER)])
    style.configure("Vertical.TScrollbar", background=RAISED, arrowcolor=MUTED)
    style.map("Vertical.TScrollbar", background=[("disabled", SURFACE), ("active", BORDER)])
