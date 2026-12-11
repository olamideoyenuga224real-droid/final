# Library Management System

A console-based library system written in **C++17**. Librarians manage the catalog and members;
members search, borrow, return, reserve and pay fines. A simulated clock lets you demonstrate
due dates and late fees without waiting weeks.

## Quick start

```bash
make          # build the program        (creates ./library)
make run      # build + run
make test     # build + run the automated tests
make clean    # remove build output
make reset-data   # delete data/library.dat to start fresh
```

**Requirements:** `g++` with C++17 support (GCC 8+ / Clang 7+) and `make`. No external libraries.

On first run the program creates `data/library.dat` with demo data. State (items, users, loans,
holds, fines, clock) is saved after every session.

## Login credentials

| Role | Username | Password |
|---|---|---|
| Librarian (admin) | `admin` | `admin123` |
| Member | `alice` | `alice123` |
| Member | `bob` | `bob123` |

## Demo script (about 2 minutes)

1. Log in as `alice` -> search `prag` -> check out item `4` (The Matrix DVD) -> log out.
2. Log in as `bob` -> try to check out `4` (fails) -> place a hold on it -> log out.
3. Log in as `admin` -> **Advance clock** by `10` days -> **Overdue report** shows Alice 3 days late.
4. As `admin`, **Return** item `4`: Alice is fined $3.00 and the item is reserved for Bob.
5. Log in as `alice` -> try to check out anything (blocked until she pays) -> **Pay fines**.

## Use-case analysis

| User | Goal | Features |
|---|---|---|
| **Member** (patron) | Find something to read or watch and borrow it | Prefix search, browse, check out, return, view loans with overdue flags |
| **Member** | Get an item someone else has | Place a hold; FIFO queue reserves the item on return |
| **Member** | Stay in good standing | See fines in the menu header, pay fines |
| **Librarian** | Keep the catalog accurate | Add / remove items (removal blocked while on loan) |
| **Librarian** | Manage who can use the system | Create Member or Librarian accounts |
| **Librarian** | Run daily operations | Overdue report (worst first), check out / return on behalf of members, advance clock |

## OOP design

| Concept | Where |
|---|---|
| **Abstraction** | `Item` and `User` are abstract (pure virtual `type()`, `loanDays()`, `lateFeePerDay()`, `role()`, `maxLoans()`, `runSession()`). |
| **Inheritance** | `Book`, `DVD`, `Magazine` extend `Item`; `Member`, `Librarian` extend `User`. |
| **Polymorphism** | `Library` only handles `Item*` / `User*`. A DVD vs a Book changes loan length and fee; `user->runSession()` shows a different menu per role. |
| **Encapsulation** | All data members are `private`; state changes go through methods that enforce rules (e.g. only `Library::checkout` can create a loan). |
| **Factory** | `Item::create` / `User::create` build the right subclass from a string (used when loading files and in menus). |
| **Composition / ownership** | `Library` owns items and users via `std::unique_ptr` (no manual `new`/`delete`). |

## UML class diagram

```mermaid
classDiagram
    class Item {
        <<abstract>>
        -int id_
        -string title_
        -string creator_
        -bool available_
        +id() int
        +title() string
        +available() bool
        +setAvailable(bool)
        +describe() string
        +type()* string
        +loanDays()* int
        +lateFeePerDay()* double
        +extra()* string
        +extraLabel()* string
        +create(type, id, title, creator, extra)$ unique_ptr~Item~
    }
    class Book {
        -string isbn_
        +loanDays() int  = 21
        +lateFeePerDay() double  = 0.25
    }
    class DVD {
        -string runtime_
        +loanDays() int  = 7
        +lateFeePerDay() double  = 1.00
    }
    class Magazine {
        -string issue_
        +loanDays() int  = 3
        +lateFeePerDay() double  = 0.50
    }
    class User {
        <<abstract>>
        -string username_
        -string name_
        -string passHash_
        -double fines_
        +checkPassword(string) bool
        +addFines(double)
        +clearFines()
        +role()* string
        +maxLoans()* size_t
        +runSession(Library, istream, ostream)*
        +hashPassword(string)$ string
        +create(role, user, name, hash)$ unique_ptr~User~
    }
    class Member {
        +maxLoans() = 5
        +runSession()
    }
    class Librarian {
        +maxLoans() = 10
        +runSession()
    }
    class Loan {
        <<struct>>
        +int itemId
        +string username
        +int dueDay
    }
    class Library {
        -map~int, Item~ items_
        -unordered_map~string, User~ users_
        -map~string, set~int~~ index_
        -unordered_map~int, deque~string~~ holds_
        -vector~Loan~ loans_
        -int day_
        +addItem() int
        +removeItem(int) Result
        +search(string) vector~Item*~
        +checkout(user, id) Result
        +returnItem(id) Result
        +placeHold(user, id) Result
        +payFines(user) Result
        +overdueReport() vector~OverdueEntry~
        +advanceDays(int)
        +save(path) bool
        +load(path) bool
    }
    Item <|-- Book
    Item <|-- DVD
    Item <|-- Magazine
    User <|-- Member
    User <|-- Librarian
    Library "1" *-- "*" Item : owns
    Library "1" *-- "*" User : owns
    Library "1" o-- "*" Loan : tracks
    Loan ..> Item : references by id
    Loan ..> User : references by username
    User ..> Library : runSession uses
```

## Data structures

| Structure | Used for | Why |
|---|---|---|
| `std::map<int, unique_ptr<Item>>` | Catalog | Keeps items sorted by ID for browsing; O(log n) lookup |
| `std::unordered_map<string, unique_ptr<User>>` | Accounts | O(1) average lookup at login |
| `std::map<string, std::set<int>>` | Inverted search index (word -> item IDs) | Ordered keys allow **prefix** search with `lower_bound` |
| `std::unordered_map<int, std::deque<string>>` | Hold queues | FIFO: push back on hold, pop front on checkout |
| `std::vector<Loan>` | Active loans | Small, scanned linearly; simple to serialize |

## Algorithm summaries

**Prefix search (`Library::search`)**
1. Tokenize each item's title, creator and type into lowercase words and store `word -> {itemIds}` in an ordered map when the item is added (removed again on delete).
2. For each query word, jump to the first key >= the word with `lower_bound`, then walk forward while keys still start with it, unioning the ID sets. This is O(log n + k).
3. Intersect the per-word result sets with `std::set_intersection`, so `"prag prog"` means *both* words must match. Stop early if the intersection becomes empty.

**Checkout rules (`Library::checkout`)** - checked in order: user and item exist -> no unpaid fines -> under the role's `maxLoans()` -> item is available -> if a hold queue exists, the requester must be at the front (they are then popped). The due day is `today + item->loanDays()` (polymorphic).

**Return and fines (`Library::returnItem`)** - `daysLate = max(0, today - dueDay)`; `fine = daysLate * item->lateFeePerDay()` (polymorphic). The fine is added to the borrower. If a hold queue is non-empty the item is marked available but stays reserved for the first person in line.

**Hold queue (`Library::placeHold`)** - rejected if the item is free with no queue, if the user already holds it or already has it. Otherwise the user is appended to the deque and told their position.

**Overdue report (`Library::overdueReport`)** - for every loan with `today > dueDay`, compute days late and accrued fine, then sort descending by days late.

**Persistence (`save` / `load`)** - a line-oriented, `|`-delimited text file (`DAY`, `NEXT`, `USER`, `ITEM`, `LOAN`, `HOLD` records). The search index is rebuilt while loading rather than stored. User text has `|` replaced with a space so it cannot corrupt the file.

**Password hashing (`User::hashPassword`)** - salted FNV-1a 64-bit hash so plaintext is never stored. *This is for demonstration only and is not secure enough for real systems.*

## Project layout

```
src/Item.h/.cpp       Item, Book, DVD, Magazine
src/User.h/.cpp       User, Member, Librarian (+ console menus)
src/Library.h/.cpp    Lending rules, search index, persistence
src/util.h            Input/format helpers
src/main.cpp          Login loop
tests/test_library.cpp  Automated tests (make test)
Makefile              all / run / test / clean / reset-data
data/library.dat      Created on first run
```

## Extensions / ideas

- Add a new media type: subclass `Item`, add one line to `Item::create` - nothing else changes.
- Add a new role (e.g. `Student` with a longer loan limit): subclass `User`, add it to `User::create`.
- Swap the text file for SQLite, or the FNV hash for bcrypt/argon2.

## Known limitations

- Time is simulated (integer "days"), not real calendar dates.
- Single user at a time; no concurrent access.
- Demo-grade password hashing.
