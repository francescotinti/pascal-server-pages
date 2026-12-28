# The interpreter (`pspscript.pas`)

**English** · [Italiano](../../tecnico/interprete.md)

Part of [`TECHNICAL.md`](../TECHNICAL.md).

It reads the text produced by the translator, builds a tree once and runs it at every request.
The compiled tree (`TPspCode`, `TPspNode`) is cached and shared among requests: **at run time a node is
never written to**; if one is needed, a new one is created. A modified page (or one of its included files, or
`before.psp`) is read again at the next request: the cache looks at the modification date and size of every
file the page depends on.

- **It understands**: `var`, `const`, `type` (records, type names, classes), procedures and functions (parameters
  by value, `const`, `var`; local variables; `Result`; `forward`; recursion), `if`, `while`, `repeat`,
  `for … to/downto`, `case` (also with ranges), `try … except`, `try … finally`, `Exit`, `Break`,
  `Continue`; 64-bit integers, reals, strings, characters, booleans, `array of`, records.
- **Predefined functions**: `Write`, `IntToStr`, `StrToInt`, `StrToIntDef`, `FloatToStr`, `StrToFloat`,
  `Length`, `Copy`, `Pos`, `Trim`, `UpperCase`, `LowerCase`, `Inc`, `Dec`, `Chr`, `Ord`, `Abs`, `Round`,
  `Trunc`, `SetLength`, `Delete`, `Insert`, `High`, `Low`.
- **The Pascal that the pages see** is the classic one, not the Blaise dialect: strings counted from 1,
  `Pos` gives 0 if it does not find. `and` and `or` always evaluate both operands. `StrToInt` of a text
  that is not a number is an error. `Inc(X, N)` and `Dec(X, N)` with two arguments are accepted; `Abs` of an
  integer gives an integer; `div` with a real is an error.
- **Type checks happen when running**, not when reading: an assignment with the wrong type is a run-time
  error on that line, not a compile error.
- **Errors**: in Italian, with file, line and column of the page (or of the included file). Compile
  error: the position of the offending name; run-time error: the start of the statement. Names
  come out in lower case.
- **Isolation**: the script does not see files, processes or the network; only the predefined functions and the
  objects registered one by one (`TPspHost`).
- **Limits per execution**: twenty million statements, 8 MB of output, 8 MB for a text built with `+`
  (`MaxText`), 200 calls one inside another, nesting of expressions and statements, one million objects. Exceeding them gives an "errore di limite" ("limit error") with
  line and column, which `except` does not catch, and a 500; the server carries on. There is no cap on time or on
  overall memory per page: the caps are on the statements executed and on the length of each text. Every page runs in the connection's fibre,
  with 4 MB of stack (reserved, not occupied).
- **Not there**: fixed-length arrays, sets, `with`, `raise`, `on E: … do`, local constants,
  nested procedures, `Variant`.
- A real literal with more than 15 digits or an exponent beyond ±22 may differ in the last digit from what
  Free Pascal would write; `FormatNumber` of a huge number (`1.5e300`) writes all the digits. Of
  `FormatDateTime` the codes `t`, `c` and `ddddd` are missing (an error says so).
- **Dates**: the types are records declared by the host (`TPspHost.AddRecordType`): a single one for the whole
  program, created at start-up, shared between requests and never modified. A member that is not a field is a
  host function named "type.member" that receives the record first (`CallHost`). Like every record they are
  copied on assignment; they cannot be compared with `=`, written with `Write` or stored in `Session`.
  `ParseDate` and `MakeDate` do not check that the date exists and do not look at what follows the text (that is
  how Blaise does it): the checks are functions of ours, `IsDate`, `IsTime`, `IsDateTime` on a text and
  `IsValidDate`, `IsValidTime`, `IsValidDateTime` on a value. Blaise's `DateAddDays` and `DateDiffDays` go through
  an instant (nanoseconds in 64 bits): outside the years 1678–2262 they give a wrong date with no error. Towards a
  database a date travels through `BindDate`, `BindTime`, `BindDateTime` of `basedb` (PostgreSQL receives it with
  its type, the others as ISO text); `DB.FieldDate`, `DB.FieldTime` and `DB.FieldDateTime` read a date column or
  an ISO text as integers (`AsDate`, `AsTime`, `AsDateTime`, `DbParseIsoDateTime`), of any year; `DB.FieldFloat`
  of a date is an error. In the site's objects (`pspbean`) `TDate`, `TTime`, `TDateTime` and `TInstant`
  are allowed types for properties, parameters and results; `CopyTo`, action arguments, `MapRow` and `PspJsonOf` (ISO
  text) know them (`doc/en/OBJECTS.md`). The zero date (`0000-00-00`) travels as `NULL` (measured on 2026-12-19: written as text,
  PostgreSQL refuses it, MariaDB and MySQL 8 accept it in a `cast`, SQLite keeps it). A `TInstant` travels through `BindInstant` (universal time; `timestamptz` on PostgreSQL)
  and is read back with `DB.FieldInstant` (`AsInstant`), only for the years 1678–2261. The real number of `AsMoment` is now only used by `DB.Field`, which writes a date the
  way SQLdb wrote it (`9-12-26`).

## Classes in the pages

A page can declare classes (`type T = class … end`) and create objects. The test pages are in
`tests/pagine-classi` and are tested by `server.livetests.pas`. How to write them is in the manual ([`MANUAL.md`](../MANUAL.md),
"Classes in the page").

- **There is**: fields, methods, constructors with arguments, `Self`, members used by name inside methods, `nil`,
  `=` and `<>`, `T = class;` for two classes that refer to each other, objects in arrays, records, parameters and
  results; `class(Base)`, `virtual`, `override`, `abstract`, `inherited` (also on its own), `is`;
  `private`, `protected`, `public`, `property … read … write`.
- **Visibility**: checked at compile time (`CheckVisible`) where the member is named: `private` holds
  for the class alone (like Delphi's `strict private`, not for the whole unit), `protected` also for those
  that extend it. **Properties**: `nkProperty` holds the node that reads and the one that writes (a field or the
  call of a method); writing through a method builds the call at run time, because
  the tree is shared among requests and is not touched.
- **Inheritance**: the extending class copies the base's lists of fields and methods and appends its own
  at the end, so the positions stay the same; `override` puts the new procedure in place of the base's
  one, a method redeclared without `override` goes at the end (it hides, it does not replace). `inherited` is
  `nkCallInherited`, with the procedure already chosen at compile time. A type is fine if the object's
  class is the expected one or one that extends it (`DescendsFrom`), checked at run time.
- **How it is made**: an object is a `TPspInstance` (value `vkInstance`, type `tyClass`); a method is a
  script procedure with `Self` in slot 1, called by going through the method list of the object's
  class (`nkCallMethod`); `Classe.Create` is `nkNew`.
- **Memory**: the execution keeps the list of the objects created and at the end of the page empties their fields
  (`ReleaseInstances`): with ARC two objects that hold each other would never be released.
  Measured with `server.livetests.pas`: 6000 requests of a thousand objects in pairs each, memory steady (from 19,368 to
  19,432 kB). The cap is one million objects per page.
- **Boundary with the host**: a page object given to a site object is a run-time error; a
  page class cannot have the name of a host type.
- **Objects in `Session` and `Application`**: whoever stores them declares it (`TPspHostObject.AcceptsPageObjects`).
  The argument is serialised (name of the class, then name and value of every field, with the lengths written;
  arrays, records and objects inside the object included) into a `vkSnapshot` value, which `PspEncodeStored` writes
  with the marker `o`; on reading, a new object is born of the class that the page declares with that name,
  without running the constructor, and the fields are filled by name according to today's type. It is a copy:
  no object is shared among requests. Limits: 32 levels (a cycle is an error), no host
  objects in the fields, shared references duplicated; a compiled site object that reads that
  key receives an error (`ForBean` in `pspengine.pas`).
- **Interfaces** (`type I = interface … end`, `interface(Base)`, `class(Base, I1, I2)`): an interface is
  a `TPspType` of kind `tyClass` with `IsInterface`, with no fields and all its methods without a body; it does
  not enter `TPspCode.Classes` and cannot be created. The class keeps in `Interfaces` those it implements (the
  base's too) and `CheckImplements` checks at compile time that it has every method, `public` and with the same
  header. `DescendsFrom` also holds for an interface (assignments, parameters, `is`, stored objects). A call
  from a variable of the interface type is an `nkCallMethod` with `ByName`: the position of the method in the
  interface is not the one in the class, so at run time the method is looked up by name in the object's class
  (from the last: one redeclared without `override` applies too).
- **There is no**: class methods, overloads, indexed properties, properties and GUIDs in interfaces,
  destructors, `as` and
  type conversions.
- Additional reserved words: `class`, `constructor`, `destructor`, `inherited`, `is`, `interface`.

The site that uses them is `examples/bottega`: the pieces of page that come up several times are classes declared
in `examples/bottega/views/before.psp` (`TComponente` with an abstract `Scrivi`; `TVetrina`; `TCampo` with
`TCampoTesto` and `TCampoParola`; `TPassi`) and the views write
`TCampoTesto.Create('nome', 'Nome', 'text').Scrivi`. A product's page shows the "Visti di recente" ("Recently
viewed"): a `TVisti` object of the views kept in `Session`, without a line of compiled code; it is remembered
only for those who already have a session, so that a public page does not open one.
