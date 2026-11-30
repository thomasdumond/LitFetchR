# Internal helpers for scheduling and unscheduling tasks.
#
# These helpers wrap the system calls (`schtasks` on Windows, `cronR` on
# Mac/Linux) so that every call returns its exit status and output. Callers
# must check the result before reporting success. They are kept small so they
# can be replaced by mocks when testing.

# Valid weekday codes, in the order used by `POSIXlt$wday` (0 = Sunday).
sched_weekdays <- c("SUN", "MON", "TUE", "WED", "THU", "FRI", "SAT")
sched_weekday_names <- c("Sunday", "Monday", "Tuesday", "Wednesday",
                         "Thursday", "Friday", "Saturday")

is_windows <- function() .Platform$OS.type == "windows"

cron_available <- function() requireNamespace("cronR", quietly = TRUE)

# Runs a system command and returns its exit status and combined output.
# Never throws: a command that cannot be run gives status 127.
sched_run <- function(command, args = character()) {
  out <- tryCatch(
    suppressWarnings(system2(command, args, stdout = TRUE, stderr = TRUE)),
    error = function(e) structure(conditionMessage(e), status = 127L)
  )
  status <- attr(out, "status")
  list(status = if (is.null(status)) 0L else as.integer(status),
       output = as.character(out))
}

# Validates and normalises `when`, `time` and `day`.
# Returns a list with the cleaned values and `day_defaulted` (TRUE when the
# day was filled in from `today`).
check_schedule_args <- function(when, time, day = NULL, today = Sys.Date()) {
  if (!is.character(when) || length(when) != 1L || is.na(when)) {
    stop("`when` must be one of DAILY, WEEKLY or MONTHLY.")
  }
  when <- toupper(trimws(when))
  if (!when %in% c("DAILY", "WEEKLY", "MONTHLY")) {
    stop("`when` must be one of DAILY, WEEKLY or MONTHLY (not '", when, "').")
  }

  if (!is.character(time) || length(time) != 1L || is.na(time) ||
      !grepl("^([0-9]|[01][0-9]|2[0-3]):[0-5][0-9]$", trimws(time))) {
    stop("`time` must be in HH:MM 24-hour clock format (for example '08:00').")
  }
  time <- sprintf("%02d:%02d",
                  as.integer(sub(":.*$", "", trimws(time))),
                  as.integer(sub("^.*:", "", trimws(time))))

  day_defaulted <- FALSE
  lt <- as.POSIXlt(today)

  if (when == "DAILY") {
    if (!is.null(day)) warning("`day` is ignored when `when` is DAILY.")
    day <- NULL
  } else if (when == "WEEKLY") {
    if (is.null(day)) {
      day <- sched_weekdays[lt$wday + 1L]
      day_defaulted <- TRUE
    } else {
      if (!is.character(day) || length(day) != 1L || is.na(day)) {
        stop("`day` must be one of MON, TUE, WED, THU, FRI, SAT, SUN ",
             "when `when` is WEEKLY.")
      }
      day <- toupper(trimws(day))
      # Also accept full English names such as "Monday"
      full <- match(day, toupper(sched_weekday_names))
      if (!is.na(full)) day <- sched_weekdays[full]
      if (!day %in% sched_weekdays) {
        stop("`day` must be one of MON, TUE, WED, THU, FRI, SAT, SUN ",
             "when `when` is WEEKLY (not '", day, "').")
      }
    }
  } else {
    # MONTHLY: day of the month, limited to 1-28 so every month has that day
    if (is.null(day)) {
      day <- min(lt$mday, 28L)
      day_defaulted <- TRUE
    } else {
      num <- suppressWarnings(as.numeric(day))
      if (length(num) != 1L || is.na(num) || num != round(num) ||
          num < 1 || num > 28) {
        stop("`day` must be a day of the month between 1 and 28 ",
             "when `when` is MONTHLY.")
      }
      day <- as.integer(num)
    }
  }

  list(when = when, time = time, day = day, day_defaulted = day_defaulted)
}

# Task names cannot hold spaces (they are replaced) or path characters.
normalize_task_id <- function(task_id) {
  if (!is.character(task_id) || length(task_id) != 1L || is.na(task_id) ||
      !nzchar(trimws(task_id))) {
    stop("`task_id` must be a single non-empty character string.")
  }
  if (grepl("[\\\\/:*?\"<>|]", task_id)) {
    stop("`task_id` cannot contain any of these characters: \\ / : * ? \" < > |")
  }
  clean <- gsub("\\s+", "-", trimws(task_id))
  if (!identical(clean, task_id)) {
    message("No spaces are allowed in `task_id`, using '", clean, "' instead.")
  }
  clean
}

# Text describing a schedule, for example "weekly on Friday at 14:00".
describe_schedule <- function(when, day, time) {
  switch(when,
         DAILY = sprintf("daily at %s", time),
         WEEKLY = sprintf("weekly on %s at %s",
                          sched_weekday_names[match(day, sched_weekdays)],
                          time),
         MONTHLY = sprintf("monthly on day %s at %s", day, time),
         sprintf("%s at %s", tolower(when), time))
}

# Formats a failed scheduler call for an error message.
format_sched_failure <- function(res) {
  out <- trimws(res$output)
  out <- out[nzchar(out)]
  paste0("Exit status: ", res$status, ".",
         if (length(out)) paste0("\nScheduler output:\n", paste(out, collapse = "\n")))
}

# WINDOWS (Task Scheduler through schtasks)
############################################

# The command stored in the task: Rscript runs the script and the output is
# appended to a log. Task Scheduler accepts at most 261 characters for it.
win_task_command <- function(script, rexe = NULL) {
  if (is.null(rexe)) {
    rexe <- file.path(R.home("bin"), "Rscript.exe")
    rexe <- tryCatch(get_short_path(rexe), error = function(e) rexe)
    if (length(rexe) != 1L || !nzchar(rexe)) {
      rexe <- file.path(R.home("bin"), "Rscript.exe")
    }
  }
  log_file <- paste0(tools::file_path_sans_ext(script), ".log")
  # Same command line as taskscheduleR uses (output is appended to a log)
  sprintf("cmd /c %s %s >> %s 2>&1",
          rexe,
          shQuote(script, type = "cmd"),
          shQuote(log_file, type = "cmd"))
}

# Escapes the characters that cannot appear as such in XML text.
xml_escape <- function(x) {
  x <- gsub("&", "&amp;", x, fixed = TRUE)
  x <- gsub("<", "&lt;", x, fixed = TRUE)
  x <- gsub(">", "&gt;", x, fixed = TRUE)
  x <- gsub("\"", "&quot;", x, fixed = TRUE)
  gsub("'", "&apos;", x, fixed = TRUE)
}

# First moment of the schedule: today when the time is still ahead, otherwise
# tomorrow. A start in the past could be counted as a missed run and start the
# task right after it is created.
win_start_boundary <- function(time, now = Sys.time()) {
  date <- as.Date(format(now, "%Y-%m-%d"))
  if (time <= format(now, "%H:%M")) date <- date + 1
  paste0(format(date, "%Y-%m-%d"), "T", time, ":00")
}

# Definition of the task as read by `schtasks /Create /XML`. The command line
# options of schtasks cannot set the power conditions or the start of a missed
# run: by default a task does not start on battery and a missed run is not made
# up. Dates and day names have a fixed form, so the regional settings of the
# computer do not matter. The task runs as the current user, only while logged
# on.
win_task_xml <- function(script, when, time, day = NULL, run_on_battery = TRUE,
                         run_if_missed = TRUE, rexe = NULL, now = Sys.time()) {
  task <- win_task_command(script, rexe)
  bool <- function(x) if (x) "true" else "false"
  tag <- function(name, value) sprintf("<%s>%s</%s>", name, value, name)

  schedule <- switch(
    when,
    DAILY = tag("ScheduleByDay", tag("DaysInterval", 1)),
    WEEKLY = tag("ScheduleByWeek", paste0(
      tag("WeeksInterval", 1),
      tag("DaysOfWeek",
          sprintf("<%s />", sched_weekday_names[match(day, sched_weekdays)]))
    )),
    MONTHLY = tag("ScheduleByMonth", paste0(
      tag("DaysOfMonth", tag("Day", day)),
      # `month.name` is always in English, as required here
      tag("Months", paste0("<", month.name, " />", collapse = ""))
    ))
  )

  c(
    "<?xml version=\"1.0\" encoding=\"UTF-16\"?>",
    paste0("<Task version=\"1.2\" ",
           "xmlns=\"http://schemas.microsoft.com/windows/2004/02/mit/task\">"),
    "<Principals>",
    "<Principal id=\"Author\">",
    tag("LogonType", "InteractiveToken"),
    "</Principal>",
    "</Principals>",
    "<Settings>",
    tag("DisallowStartIfOnBatteries", bool(!run_on_battery)),
    tag("StopIfGoingOnBatteries", bool(!run_on_battery)),
    tag("MultipleInstancesPolicy", "IgnoreNew"),
    tag("StartWhenAvailable", bool(run_if_missed)),
    "</Settings>",
    "<Triggers>",
    "<CalendarTrigger>",
    tag("StartBoundary", win_start_boundary(time, now)),
    schedule,
    "</CalendarTrigger>",
    "</Triggers>",
    "<Actions Context=\"Author\">",
    "<Exec>",
    tag("Command", "cmd"),
    tag("Arguments", xml_escape(sub("^cmd ", "", task))),
    "</Exec>",
    "</Actions>",
    "</Task>"
  )
}

# Writes lines as UTF-16 (little endian, with byte order mark), the encoding
# of Task Scheduler definitions.
write_utf16 <- function(lines, path) {
  text <- paste0(paste(lines, collapse = "\r\n"), "\r\n")
  bytes <- iconv(enc2utf8(text), "UTF-8", "UTF-16LE", toRaw = TRUE)[[1]]
  writeBin(c(as.raw(c(0xff, 0xfe)), bytes), path)
}

# Creates the task from its XML definition, written to a temporary file that
# is deleted afterwards.
win_task_create <- function(task_id, script, when, time, day = NULL,
                            run_on_battery = TRUE, run_if_missed = TRUE) {
  xml_file <- tempfile("litfetchr_task_", fileext = ".xml")
  on.exit(unlink(xml_file))
  write_utf16(win_task_xml(script, when, time, day, run_on_battery,
                           run_if_missed), xml_file)
  sched_run("schtasks", c("/Create",
                          "/TN", shQuote(task_id, type = "cmd"),
                          "/XML", shQuote(xml_file, type = "cmd")))
}

win_task_delete <- function(task_id) {
  sched_run("schtasks", c("/Delete", "/TN", shQuote(task_id, type = "cmd"),
                          "/F"))
}

# Reads the registered task. The XML is language independent and gives the
# recurrence. The CSV gives the next run time and status (shown as is, because
# the wording depends on the Windows language).
# Returns list(exists, output, info) where info is NULL when not found.
win_task_query <- function(task_id) {
  tn <- shQuote(task_id, type = "cmd")
  csv <- sched_run("schtasks", c("/Query", "/TN", tn, "/V", "/FO", "CSV",
                                 "/NH"))
  if (csv$status != 0L) {
    return(list(exists = FALSE, output = csv$output, info = NULL))
  }
  xml <- sched_run("schtasks", c("/Query", "/TN", tn, "/XML"))
  info <- parse_task_csv(csv$output)
  if (xml$status == 0L) {
    parsed <- tryCatch(parse_task_xml(xml$output), error = function(e) NULL)
    if (!is.null(parsed)) info <- c(info, parsed)
  }
  list(exists = TRUE, output = csv$output, info = info)
}

# Next run time and status from `schtasks /Query /V /FO CSV /NH`
parse_task_csv <- function(lines) {
  lines <- lines[grepl("^\"", lines)]
  res <- list(next_run = NA_character_, status = NA_character_)
  if (!length(lines)) return(res)
  df <- tryCatch(
    utils::read.csv(text = lines[1], header = FALSE, colClasses = "character",
                    fill = TRUE),
    error = function(e) NULL
  )
  if (is.null(df) || ncol(df) < 4L) return(res)
  res$next_run <- df[[3]]
  res$status <- df[[4]]
  res
}

# Recurrence, start and enabled flag from the task definition XML
parse_task_xml <- function(lines) {
  txt <- paste(lines, collapse = "\n")
  txt <- sub("^\\s*<\\?xml[^>]*\\?>", "", txt)
  doc <- xml2::read_xml(txt)
  xml2::xml_ns_strip(doc)
  trig <- xml2::xml_find_first(doc, ".//Triggers/CalendarTrigger")
  if (inherits(trig, "xml_missing")) return(NULL)

  start <- xml2::xml_text(xml2::xml_find_first(trig, "./StartBoundary"))
  has <- function(path) !inherits(xml2::xml_find_first(trig, path), "xml_missing")
  type <- if (has("./ScheduleByWeek")) {
    "WEEKLY"
  } else if (has("./ScheduleByMonth")) {
    "MONTHLY"
  } else if (has("./ScheduleByDay")) {
    "DAILY"
  } else {
    NA_character_
  }
  days <- character()
  if (identical(type, "WEEKLY")) {
    days <- xml2::xml_name(xml2::xml_children(
      xml2::xml_find_first(trig, "./ScheduleByWeek/DaysOfWeek")))
  } else if (identical(type, "MONTHLY")) {
    days <- xml2::xml_text(xml2::xml_children(
      xml2::xml_find_first(trig, "./ScheduleByMonth/DaysOfMonth")))
  }
  enabled_txt <- c(
    xml2::xml_text(xml2::xml_find_first(doc, ".//Settings/Enabled")),
    xml2::xml_text(xml2::xml_find_first(trig, "./Enabled"))
  )
  # A setting left out of the definition has its Windows default.
  setting <- function(name, default) {
    value <- xml2::xml_text(
      xml2::xml_find_first(doc, paste0(".//Settings/", name))
    )
    if (is.na(value)) default else tolower(trimws(value)) == "true"
  }
  no_battery_start <- setting("DisallowStartIfOnBatteries", TRUE)
  battery_stop <- setting("StopIfGoingOnBatteries", TRUE)
  list(
    type = type,
    days = days,
    start_date = if (is.na(start)) NA_character_ else substr(start, 1, 10),
    start_time = if (is.na(start)) NA_character_ else substr(start, 12, 16),
    enabled = !any(tolower(enabled_txt) == "false", na.rm = TRUE),
    run_on_battery = !no_battery_start && !battery_stop,
    run_if_missed = setting("StartWhenAvailable", FALSE)
  )
}

# Compares what is registered with what was requested.
# Returns a character vector of differences (empty when all matches).
compare_win_task <- function(info, when, day, time, run_on_battery = TRUE,
                             run_if_missed = TRUE) {
  diffs <- character()
  if (is.null(info$type) || is.na(info$type)) {
    return("the recurrence could not be read from the registered task")
  }
  if (!identical(info$type, when)) {
    diffs <- c(diffs, sprintf("recurrence is %s instead of %s",
                              info$type, when))
  }
  if (identical(when, "WEEKLY") && identical(info$type, "WEEKLY")) {
    want <- sched_weekday_names[match(day, sched_weekdays)]
    if (!identical(info$days, want)) {
      diffs <- c(diffs, sprintf("weekday is %s instead of %s",
                                paste(info$days, collapse = ","), want))
    }
  }
  if (identical(when, "MONTHLY") && identical(info$type, "MONTHLY")) {
    if (!identical(info$days, as.character(day))) {
      diffs <- c(diffs, sprintf("day of month is %s instead of %s",
                                paste(info$days, collapse = ","), day))
    }
  }
  if (!identical(info$start_time, time)) {
    diffs <- c(diffs, sprintf("start time is %s instead of %s",
                              info$start_time, time))
  }
  if (isFALSE(info$enabled)) diffs <- c(diffs, "the task is disabled")
  if (!identical(info$run_on_battery, run_on_battery)) {
    diffs <- c(diffs, if (run_on_battery) {
      "the task would not run on battery power"
    } else {
      "the task would run on battery power"
    })
  }
  if (!identical(info$run_if_missed, run_if_missed)) {
    diffs <- c(diffs, if (run_if_missed) {
      "a missed run would not be started later"
    } else {
      "a missed run would be started later"
    })
  }
  diffs
}

# Stops unless the argument is a single TRUE or FALSE.
check_flag <- function(x, name) {
  if (!isTRUE(x) && !isFALSE(x)) {
    stop("`", name, "` must be TRUE or FALSE.", call. = FALSE)
  }
  invisible(x)
}

# Lines telling how a Windows task behaves on battery and after a missed run.
describe_power_settings <- function(run_on_battery, run_if_missed) {
  c(
    paste0("  On battery: ", if (run_on_battery) {
      "yes, the task also runs when the computer is not plugged in"
    } else {
      "no, the task runs only when the computer is plugged in"
    }),
    paste0("  Missed run: ", if (run_if_missed) {
      "started as soon as possible once the computer is available again"
    } else {
      "skipped, the next scheduled run retrieves the records"
    })
  )
}

# MAC / LINUX (cronR)
######################

# Lines of the user's crontab (empty when there is none)
cron_lines <- function() {
  # cron_ls() prints the crontab with message() and returns it invisibly as
  # one text block with embedded line breaks, so it is split into lines.
  x <- tryCatch(suppressMessages(suppressWarnings(cronR::cron_ls())),
                error = function(e) NULL)
  if (is.null(x)) return(character())
  unlist(strsplit(as.character(x), "\r?\n"))
}

# Adds the entry. Returns NULL on success or the error message.
cron_create <- function(task_id, script, when, time, day = NULL) {
  tryCatch({
    cmd <- cronR::cron_rscript(script)
    # `ask = FALSE`: cronR otherwise waits for the user to type "y", which
    # never works in scripts and breaks pasted code. The summary shown by
    # auto_LitFetchR_setup() replaces cronR's own messages.
    suppressMessages({
      if (when == "DAILY") {
        cronR::cron_add(command = cmd, frequency = "daily", at = time,
                        id = task_id, ask = FALSE)
      } else if (when == "WEEKLY") {
        # cron counts days of the week from 0 (Sunday)
        cronR::cron_add(command = cmd, frequency = "daily", at = time,
                        days_of_week = match(day, sched_weekdays) - 1L,
                        id = task_id, ask = FALSE)
      } else {
        # The "monthly" template of cronR also sets the day of the week to
        # Monday, and cron then runs the job on the day of the month OR on
        # Mondays. The plain "daily" template leaves both fields free.
        cronR::cron_add(command = cmd, frequency = "daily", at = time,
                        days_of_month = day, id = task_id, ask = FALSE)
      }
    })
    NULL
  }, error = function(e) conditionMessage(e))
}

# Removes the entry. Returns NULL on success or the error message.
cron_delete <- function(task_id) {
  tryCatch({
    suppressMessages(cronR::cron_rm(task_id, ask = FALSE))
    NULL
  }, error = function(e) conditionMessage(e))
}

# Finds the crontab lines of a cronR job. cronR writes a comment line holding
# the id ("## id: <id>"), then other comment lines (tags, description) and
# finally the schedule line. Only that comment line is matched, so the id is
# not confused with a path or command of another job.
cron_find <- function(task_id, lines = cron_lines()) {
  esc <- gsub("([.|()\\^{}+$*?]|\\[|\\])", "\\\\\\1", task_id)
  pat <- paste0("^\\s*#+\\s*id:\\s*", esc, "\\s*$")
  hit <- grep(pat, lines)
  if (!length(hit)) return(NULL)
  i <- hit[length(hit)]
  later <- lines[seq_along(lines) > i]
  later <- later[nzchar(trimws(later)) & !grepl("^\\s*#", later)]
  sched <- if (length(later)) later[1L] else NA_character_
  list(id_line = lines[i], schedule_line = sched)
}
