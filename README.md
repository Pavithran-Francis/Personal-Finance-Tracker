# Personal Finance Tracker

A Mac app that reads your Bank of Ceylon text messages and tells you what you can safely
spend. Everything stays on your Mac.

![Home: safe to spend, forecast and warnings](docs/mac-home.png)

![Transactions, with a missing bank text spotted](docs/mac-transactions.png)

*The figures shown are made up.*

## What it does

- **Updates itself.** Picks up new BOC texts from the Messages app while it is open, or you can
  paste them. Repeats are left out, and if a text is missing the app notices, because the
  balances no longer add up.
- **Spots returned payments.** When a payment fails, BOC gives the money back without a text.
  The app sees the balance recover and doesn't count it as spending.
- **Safe to spend.** How much you can spend each day and still cover your bills, looking at
  every payday in the next two months.
- **Forecast.** Your likely balance at the end of the month, with a range. It appears after a
  week of transactions.
- **Budgets.** Warns you when you are on pace to overspend, not only once you have.
- **Bills and income.** Rent, salary and other regular payments count towards the forecast.
- **Ask.** Questions such as "Can I afford a Rs 40,000 phone?", answered by Apple's model on
  your Mac. The app does the sums and the model only explains them.

BOC texts don't say where you spent the money, so you choose the category. The app suggests
one when it has seen similar payments before.

## Getting started

You need macOS 26 or newer and Xcode 26 or newer. Ask also needs Apple Intelligence.

```
git clone https://github.com/Pavithran-Francis/Personal-Finance-Tracker.git
cd Personal-Finance-Tracker
./mac/build.sh --install
```

This puts **Personal Finance** in the Applications folder inside your home folder. Then:

1. Click **Update from Messages** and follow the steps, or click **Add bank texts** and paste
   your messages.
2. Add your salary, rent and other regular payments under **Bills & Income**.
3. Set limits under **Budgets** for anything you want to keep an eye on.

### Permission to read Messages

macOS only lets an app read Messages if you give it **Full Disk Access**, which is a broad
permission. The app uses it to read texts from the sender BOC and nothing else, and it can't
change anything in Messages. The code is in `mac/Sources/PersonalFinance/MessagesReader.swift`.
Your texts must already show up in Messages on your Mac. If you build the app again, macOS
treats it as a new app: remove the old entry under Full Disk Access and add it again.

Every change can be undone with Cmd+Z. To bring in data from the Python version, choose
**File > Import File** and open `PFT Transactions.json`. It goes into its own account called
Imported.

## How the forecast works

Likely balance = balance now + expected income - bills due - usual daily spending.

Usual daily spending is the average over up to 90 days, not counting regular bills. The range
is meant to cover about 8 in 10 outcomes if your spending keeps varying as it has. Income that
isn't listed under Bills & Income is not assumed. It is an estimate, not a promise.

## Your data

Saved in `~/Library/Application Support/Personal Finance/book.json`, only on your Mac. A
damaged file is copied aside before anything is overwritten.

## Project layout

```
FinanceKit/     Reading texts, balances, budgets and forecasts, shared by both apps
mac/            The Mac app
ios/            The iPhone app, which also uses two files from mac/
main.py, finance_tracker/, tests/, assets/, sample_data/     The earlier Python version
```

To run the tests:

```
swift test --package-path FinanceKit
swift test --package-path mac
```

## The iPhone app

<img src="docs/iphone-home.png" width="280" alt="The iPhone home screen, with made-up figures">

The same forecast, budgets and questions on iPhone, with a notification when you are
overspending and one to choose a category as each payment arrives. It is new and still being
tested on a real phone. It needs iOS 26 or newer.

1. Add your Apple account in Xcode, under Settings > Accounts.
2. Make a file called `ios/Local.xcconfig` holding `DEVELOPMENT_TEAM = ` and your team ID. Git
   ignores this file.
3. Connect your iPhone, turn on Developer Mode on it, and run `./ios/install.sh`. With a free
   Apple account the app stops opening after 7 days. Run the same command again to renew it.
   Your data stays on the phone, as long as you don't delete the app.
4. In the app, open Settings and follow the steps under Automatic updates. iPhone apps can't
   read Messages, so an automation in Shortcuts passes each BOC text to the app.

To start with your Mac's data, choose **File > Save Copy for iPhone** on the Mac, AirDrop the
file, and open it from Settings in the iPhone app. The two don't sync after that.

## The Python version

The earlier version still works, and runs on Windows and Linux too.

![The Python version](docs/transactions.png)

### Features

- Add, edit and delete transactions, with a confirmation before anything is deleted
- Search as you type, filter by month or type, and sort by any column
- See income, expenses and net balance, for everything or for one month
- Charts for spending by category and for income against expenses by month
- Import from text or CSV files, with a reason given for any line that is skipped
- Export everything to CSV for Excel, Numbers or Google Sheets

### Getting started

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

### Shortcuts

| Key | Action |
|---|---|
| Cmd+N (Ctrl+N on Windows and Linux) | Add a transaction |
| Double-click or Enter on a row | Edit it |
| Delete | Delete the selected rows |
| Enter / Escape in the form | Save / go back |

### Importing files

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

### Your data

Transactions are saved after every change in `PFT Transactions.json`, next to
`main.py`. Git ignores this file, so you won't publish it by accident. To keep the
data somewhere else, run `python3 main.py --data /path/to/file.json`.

If the file is ever damaged, the app keeps a backup copy beside it and tells you.

**Coming from the original version?** Copy your old `PFT Transactions.json` next to
`main.py`. The format hasn't changed.

### Project layout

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
take it further, first in Python and then as a Mac app. The original is still in this repository's git history.

**Fixed in the Python version**

- Moving a transaction to another existing category said it worked but changed nothing
- An empty search on the Delete page selected every row, and Delete didn't ask first
- A damaged data file was overwritten by the next save
- One bad line in an import silently blocked every line after it
- Impossible dates, and amounts such as `nan`, were accepted
- Editing with nothing selected caused an error
- The app only worked when started from its own folder

**Added in the Python version**

- The new interface, filters, charts, CSV import and export, backups and tests

## Author

Pavithran Francis

First written for Semester 1 of Computer Science at IIT Sri Lanka, in partnership with
the University of Westminster.
