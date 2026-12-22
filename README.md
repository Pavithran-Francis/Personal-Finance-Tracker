# Personal Finance Tracker

A desktop app for recording income and expenses and seeing where the money goes.
It is built with Python and Tkinter, with nothing extra to install, and your data
stays in a file on your own computer.

![The transactions page](docs/transactions.png)

![The summary page](docs/summary.png)

## Features

- Add, edit and delete transactions, with a confirmation before anything is deleted
- Search as you type, filter by month or type, and sort by any column
- See income, expenses and net balance, for everything or for one month
- Charts for spending by category and for income against expenses by month
- Import from text or CSV files, with a reason given for any line that is skipped
- Export everything to CSV for Excel, Numbers or Google Sheets

## Getting started

You need Python 3.9 or newer with Tk 8.6 or newer. The installer from
[python.org](https://www.python.org/downloads/) includes both.

```
git clone https://github.com/Pavithran-Francis/Personal-Finance-Tracker.git
cd Personal-Finance-Tracker
python3 main.py
```

On Windows, use `python main.py`.

To try it with example data, choose **Import file** and open
`sample_data/sample_transactions.txt`.

**If it won't start**

- *"This app needs Tk 8.6 or newer"*: the Python that comes with Apple's developer
  tools has an old version of Tk. Install Python from python.org and use that one.
- *"Python was installed without Tkinter"*: on Ubuntu or Debian, run
  `sudo apt install python3-tk`. With Homebrew, run `brew install python-tk`.

## Shortcuts

| Key | Action |
|---|---|
| Cmd+N (Ctrl+N on Windows and Linux) | Add a transaction |
| Double-click or Enter on a row | Edit it |
| Delete | Delete the selected rows |
| Enter / Escape in the form | Save / go back |

## Importing files

Put one transaction on each line. The four fields can be in any order, separated by
commas, semicolons or tabs:

```
100.09, Groceries, 2024-04-01, expense
200.00, Income, Freelance, 2024-04-14
```

- Dates must start with the year: `2024-04-01`, `2024/04/01` or `2024.04.01`.
- Amounts must be greater than zero.
- CSV files can start with a header row naming the columns `Category`, `Amount`,
  `Transaction Type` (or `Type`) and `Date`.

You see how many transactions were found, and which lines will be skipped, before
anything is added. Importing the same file twice adds everything twice.

## Your data

Transactions are saved after every change in `PFT Transactions.json`, next to
`main.py`. Git ignores this file, so you won't publish it by accident. To keep the
data somewhere else, run `python3 main.py --data /path/to/file.json`.

If the file is ever damaged, the app keeps a backup copy beside it and tells you.

**Coming from the original version?** Copy your old `PFT Transactions.json` next to
`main.py`. The format hasn't changed.

## Project layout

```
main.py                 Starts the app
finance_tracker/
    models.py           Transactions, validation and totals
    storage.py          Loading, saving and backups
    importer.py         Text and CSV import, CSV export
    app.py              The window and its pages
    charts.py           The two charts
    theme.py            Colours and fonts
tests/                  Automated tests
sample_data/            Example transactions to import
assets/                 Icons
```

To run the tests:

```
python3 -m pip install pytest
python3 -m pytest
```

## What changed since first year

I wrote the original by hand, without AI, as a first-semester coursework project: one
1,440-line file. I later came back to it with Claude Code to fix what I had missed and
take it further. The original is still in this repository's git history.

**Fixed**

- Moving a transaction to another existing category said it worked but changed nothing
- An empty search on the Delete page selected every row, and Delete didn't ask first
- A damaged data file was overwritten by the next save
- One bad line in an import silently blocked every line after it
- Impossible dates, and amounts such as `nan`, were accepted
- Editing with nothing selected caused an error
- The app only worked when started from its own folder

**Added**

- The new interface, filters, charts, CSV import and export, backups and tests

## Author

Pavithran Francis

First written for Semester 1 of Computer Science at IIT Sri Lanka, in partnership with
the University of Westminster.
