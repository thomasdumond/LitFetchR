# Changelog

## LitFetchR 1.1.1

Bug fix release.

- On Windows, the window that opens while a scheduled task runs now says
  that LitFetchR is retrieving references, that it can be ignored or
  minimised, and that closing it stops the run (it was empty before).
  Only the scripts of new tasks have this message.
- On Windows, scheduled tasks now run on battery power as well as
  plugged in. Before, a task did not start on a laptop running on
  battery. Existing tasks are not changed: remove them with
  [`remove_scheduled_task()`](https://thomasdumond.github.io/LitFetchR/reference/remove_scheduled_task.md)
  and create them again. On every system, a run missed because the
  computer was off or asleep is not made up: the next run, or
  [`manual_fetch()`](https://thomasdumond.github.io/LitFetchR/reference/manual_fetch.md),
  retrieves the references. The confirmation message now says so.
- PubMed books and book chapters (NCBI Bookshelf records, for example
  reports of national academies and StatPearls chapters) are now
  retrieved. Before, the PubMed extractor only read journal articles: a
  book record was counted among the results, left out of the output,
  recorded as seen, and reported as `success` in the run log, so it was
  never returned later. Their metadata are now extracted into the same
  12 columns, with the ISBN. For a chapter, `title` is the title of the
  chapter and `journal` the title of the book. For a whole book, `title`
  is the title of the book and `journal` the title of its collection, if
  it has one. Records already marked as seen by an earlier version stay
  marked: to retrieve them, run
  [`manual_fetch()`](https://thomasdumond.github.io/LitFetchR/reference/manual_fetch.md)
  in a new project folder.
- A PubMed record that comes back in neither form (for example a
  withdrawn record) is no longer lost silently. It is kept as a row with
  an empty title and reported in the run log as `partial` (“could not be
  parsed”), as for Web of Science.

## LitFetchR 1.1.0

CRAN release: 2026-11-12

Reliability and transparency release. Each retrieval is now recorded in
a run log, scheduling is verified instead of assumed, and a failure on
one platform no longer affects the others or the history of seen
records. The exported function interface is unchanged apart from two new
optional arguments: `day` in
[`auto_LitFetchR_setup()`](https://thomasdumond.github.io/LitFetchR/reference/auto_LitFetchR_setup.md),
and `output_format` in
[`manual_fetch()`](https://thomasdumond.github.io/LitFetchR/reference/manual_fetch.md),
[`auto_LitFetchR_setup()`](https://thomasdumond.github.io/LitFetchR/reference/auto_LitFetchR_setup.md)
and
[`dedup_refs()`](https://thomasdumond.github.io/LitFetchR/reference/dedup_refs.md).

###### Output format

- New argument `output_format` in
  [`manual_fetch()`](https://thomasdumond.github.io/LitFetchR/reference/manual_fetch.md),
  [`auto_LitFetchR_setup()`](https://thomasdumond.github.io/LitFetchR/reference/auto_LitFetchR_setup.md)
  and
  [`dedup_refs()`](https://thomasdumond.github.io/LitFetchR/reference/dedup_refs.md):
  `"csv"` (the default, unchanged) or `"ris"`. RIS files
  (`citationsRIS_<date and time>.ris`) are read by most reference
  managers and screening tools, for example Covidence, which does not
  accept CSV. Each record is a journal article with one `AU` line per
  author (the platforms give surnames separated by commas), and the
  title, journal, year, volume, issue, pages, abstract, DOI, ISBN,
  platform identifier and platform name. Tasks and scripts created by
  earlier versions keep writing CSV files.

###### Run log

- New file `run_log.csv` in the project directory. Every run, manual or
  scheduled, adds one row per saved search and platform with the date
  and time, the versions of LitFetchR and R, the run mode (`manual` or
  `scheduled:<task name>`), the search string as read from
  `search_list.txt`, the exact query submitted to the platform, the
  number of results and of new records, the status (`success`,
  `no_results`, `partial` or `error`) and any error message.
- For PubMed the query translation returned by the platform is stored.
  For Web of Science the number of retrieved records per source database
  is stored, derived from the prefix of the record identifiers.
- A problem found before any platform is queried (missing or invalid
  `search_list.txt`, no platform selected) is logged as a row with the
  platform `all` and the status `error`.
- The `id_log` sheet of `history_id.xlsx` has a new `search_name`
  column. Existing files are upgraded in place. A `run_log.csv` made by
  an earlier development version is upgraded in place as well.

###### Search strings

- One internal helper now builds the exact query sent to each platform,
  so that the counts shown by
  [`create_save_search()`](https://thomasdumond.github.io/LitFetchR/reference/create_save_search.md)
  and the records retrieved by
  [`manual_fetch()`](https://thomasdumond.github.io/LitFetchR/reference/manual_fetch.md)
  always use the same query.
- The exclusion operator is written the way each platform needs it,
  outside quoted phrases: `AND NOT` for Scopus and `NOT` for PubMed and
  Web of Science. A typed `AND NOT` is no longer duplicated for Scopus.
  Previously retrieval sent the raw string to Scopus, and PubMed ignored
  the `NOT` of an `AND NOT` and returned the records to be excluded.
  Searches containing exclusions can therefore return different,
  correct, results than in 1.0.0.
- [`create_save_search()`](https://thomasdumond.github.io/LitFetchR/reference/create_save_search.md)
  no longer ends the session when a platform rejects a search. The count
  for that platform is shown as unavailable, together with the
  platform’s message and the query sent.
- Search strings containing `&`, `#` or `+` are now sent correctly to
  all three platforms. They were not protected in the request, so PubMed
  silently searched only the part before the `&` (returning unrelated
  results) and Web of Science and Scopus rejected the request.

###### create_save_search() and search_list.txt

- Selecting `exit` or `summary` offers to save a search of the session
  when none has been saved.
- All questions of the saving flow behave the same way: an invalid
  answer is asked again, an empty answer cancels and returns to the
  search prompt, and the valid range is shown for the index question.
  Names are checked before saving (empty names, `=` and regular
  expression characters).
- `search_list.txt` is validated before any platform is queried: a
  missing or empty file, a line without `=`, an empty name or query and
  duplicate names stop the run with a clear message. Files with
  duplicate names were accepted by 1.0.0 and now stop the run.
- Spaces around the name and the query (`name = query`) and a byte order
  mark written by some editors are ignored. A `directory` that is not a
  single text string now gives a readable message.

###### Scheduling

- [`auto_LitFetchR_setup()`](https://thomasdumond.github.io/LitFetchR/reference/auto_LitFetchR_setup.md)
  reports “Task scheduled!” only after the scheduler accepted the task
  and the task was read back. A short summary (recurrence, next run
  time, status) is printed. If the scheduler returns an error, the
  function stops and shows the scheduler’s message. If the task cannot
  be confirmed, a warning is given.
- New argument `day`: the weekday of a weekly task (MON to SUN) or the
  day of the month of a monthly task (1 to 28). The default is the
  weekday or day of the month of today. Weekly tasks previously ran
  every day, and no start date is passed any more, so regional date
  settings no longer matter.
- A task with the same name is never overwritten. Use
  [`remove_scheduled_task()`](https://thomasdumond.github.io/LitFetchR/reference/remove_scheduled_task.md)
  first.
- A project folder whose path is too long for the Windows Task Scheduler
  (its command is limited to 261 characters and contains the script path
  twice) is refused before anything is created, with a message that says
  so and suggests a shorter path.
- The generated script wrote Windows paths unescaped and could not be
  parsed. This is fixed, and the script is checked before the task is
  created.
- The generated script records the name of the task in the run log and
  ends with a non-zero exit status when the run failed or finished with
  a problem.
- [`remove_scheduled_task()`](https://thomasdumond.github.io/LitFetchR/reference/remove_scheduled_task.md)
  reports what actually happened.
- The package now calls the Windows `schtasks` command directly and no
  longer uses taskscheduleR, which is removed from the suggested
  packages. On macOS and Linux the task is still created with `cronR`,
  without its interactive confirmation question, and the new job is now
  found in the crontab afterwards (the crontab is read line by line). A
  monthly cron task now runs only on the chosen day of the month (the
  template of `cronR` also added every Monday).

###### Failure handling

- Each platform is queried independently. A failure on one platform is
  logged and warned about, and the other platforms continue. The run
  stops only when all selected platforms fail.
- The output file is written first and `history_id.xlsx` is updated
  afterwards, only with the identifiers of records actually retrieved. A
  failed platform or a failed output therefore never marks records as
  seen, and the records are retrieved at the next run.
- When no record is new, no CSV or deduplication file is written. With
  `dedup = TRUE` and no new record the deduplication step is skipped
  instead of failing.
- Messages about existing history files were reworded (“Updating
  existing history_id.xlsx.”).
- A history file that is open in another program (for example Excel) or
  damaged now gives a readable message. If the history cannot be updated
  after the output file was written, the run is reported as a problem (a
  scheduled run ends with a non-zero exit status) and the references are
  returned again at the next run. Before, only a technical warning
  appeared and the run counted as successful.
- The same record found by two searches on Web of Science or Scopus is
  kept once in the CSV (PubMed already did so).
- The warning shown when `run_log.csv` cannot be written now says why
  and what to do.

###### Data quality

- Italic, bold, subscript and similar inline tags (`<i>`, `<b>`,
  `<sub>`, `<bold>`, `<italic>` and others) are now removed from titles
  and abstracts of Web of Science and Scopus records, keeping the text
  (for example `<i>Vibrio harveyi</i>` becomes `Vibrio harveyi`). About
  3% of the titles from Web of Science carried them, and the same title
  could then differ between platforms. Only the literal tags are
  removed, so `p < 0.05` is unchanged.

## LitFetchR 1.0.0

CRAN release: 2026-06-18

Major reworking of the retrieval pipeline, consolidating a series of
performance, reliability, and data-quality improvements. The exported
function interface is unchanged apart from two new optional arguments to
[`save_api_keys()`](https://thomasdumond.github.io/LitFetchR/reference/save_api_keys.md)
(`scp_insttoken` and `ncbi_api_key`), but the returned data frame has
changed (see “Output columns” below).

###### Output columns

- The `issue` column has been renamed to `number`. Code that referred to
  the output column by the name `issue` must be updated.
- Added `pages` and `isbn` columns to the output of all three
  extractors.
- The returned data frame is now a consistent 12 columns across Web of
  Science, Scopus, and PubMed:
  `author, year, title, journal, volume, number, abstract, doi, pages, isbn, source, platform_id`.

###### Performance

- Web of Science and Scopus extractors no longer make individual
  per-record API calls. All metadata is now extracted directly from the
  batch search responses, greatly reducing the number of API requests
  and the time per run.
- PubMed record details are now fetched in batches of 200 PMIDs per call
  instead of one call per record.
- Replaced row-by-row `rbind` accumulation with list collection and a
  single combine in all three extractors.
- Removed a redundant save-and-reread of `history_id.xlsx` during
  extraction.

###### API keys and authentication

- The Scopus API key is now sent as the `X-ELS-APIKey` request header
  instead of a URL query parameter, matching Elsevier’s current
  requirements.
- Added optional support for a Scopus institutional token. Set it with
  `save_api_keys(scp_insttoken = "...")`; when present it is sent as the
  `X-ELS-Insttoken` header on all Scopus requests. Some institutional
  subscriptions require it.
- [`save_api_keys()`](https://thomasdumond.github.io/LitFetchR/reference/save_api_keys.md)
  can now save an optional NCBI/PubMed API key with
  `save_api_keys(ncbi_api_key = "...")`, which enables a higher PubMed
  request rate. Previously this key had to be added to `.Renviron` by
  hand.

###### Reliability and error handling

- Rate-limit responses (HTTP 429) are now retried in a dedicated loop
  that respects the `Retry-After` header.
- Authentication failures (HTTP 401/403) now fail immediately with a
  clear diagnostic message instead of retrying.
- Every request now has a 60-second timeout.
- PubMed requests now respect NCBI rate limits, using a faster rate when
  the optional `ncbi_api_key` environment variable is set.
- [`create_save_search()`](https://thomasdumond.github.io/LitFetchR/reference/create_save_search.md)
  now uses the same retrying HTTP helper as the extractors rather than
  bare requests.
- The list of already-seen record IDs is now saved only after extraction
  succeeds, so an interrupted run no longer marks records as fetched.
- Search strings containing `=` are now parsed correctly from
  `search_list.txt`.
- Fixed handling of searches that return zero results in all three
  extractors.

###### Data quality

- Superscript/subscript markup (`<sup>`/`<inf>` tags) is now stripped
  from Scopus and Web of Science titles and abstracts while preserving
  their content (e.g. `10<sup>2</sup>` becomes `102`), matching Scopus’
  own export format. Bare `<` and `>` used as mathematical operators
  (e.g. `p < 0.05`) are preserved.
- Web of Science extraction now handles more record types correctly:
  DIIDW patents (inventors, year, and Derwent abstract), multi-language
  abstracts from CSCD/KJD/SCIELO (preferring the English variant), and
  BCI/ZOOREC book-chapter journal titles. Italic terms in CABI titles
  and abstracts are reconstructed in place, and the article URL is used
  as a fallback when no DOI is available.

###### History files

- Per-run timestamped sheets in the history files have been replaced
  with append-only log sheets, keeping a single growing record instead
  of one sheet per run.

## LitFetchR 0.2.2

CRAN release: 2026-04-14

- Fixes bug in
  [`manual_fetch()`](https://thomasdumond.github.io/LitFetchR/reference/manual_fetch.md):
  removed a chunk of code that was calling ‘scp_api_key’ before it was
  created in the internal function
  [`extract_scp_list()`](https://thomasdumond.github.io/LitFetchR/reference/extract_scp_list.md).
  (see github issue
  <https://github.com/thomasdumond/LitFetchR/issues/2#issue-4259003613>)

## LitFetchR 0.2.1

CRAN release: 2026-02-10

*CRAN release: 2026-02-10* \* Added ‘directory’ arguments to functions
creating files so users can choose in which directory they are created.

- Added option to choose which literature platform to access when
  creating the search string using
  [`create_save_search()`](https://thomasdumond.github.io/LitFetchR/reference/create_save_search.md)
  function.

- Information messages can now be suppressed, if needed, using the
  function [`suppressMessages()`](https://rdrr.io/r/base/message.html).

- This was the first version

## LitFetchR 0.2.0

- New data extraction strategy improving quality and consistency.

## LitFetchR 0.1.1

- Deduplication of references using ASySD made optional.

- Added an option to choose or not the automatic opening of the
  references after each retrieval.

## LitFetchR 0.1.0

- Initial GitHub upload.
