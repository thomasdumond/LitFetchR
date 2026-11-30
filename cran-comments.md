## R CMD check results

0 errors | 0 warnings on win-builder (R-devel and R-release 4.6.2) and locally
(Windows 11, R 4.3.1).

* Suggests or Enhances not in mainstream repositories: ASySD
  ASySD is only on GitHub (<https://github.com/camaradesuk/ASySD>). It is used
  only by the optional dedup_refs(), guarded with requireNamespace().

* Local check only: 'cronR' (suggested, used for scheduling on macOS/Linux,
  also guarded) not available, and "unable to verify current time".

## Update from 1.1.0 to 1.1.1

We know this follows 1.1.0 (2026-11-12) closely. It fixes two problems found
while using 1.1.0 on real data, both of which can make a literature search
incomplete without the user noticing:

* PubMed book records were not retrieved, yet were marked as retrieved and
  reported as successful, so they were never returned later.
* On Windows, scheduled tasks did not start on battery power, so searches were
  skipped on laptops.

In addition, the window of a running Windows task now explains what it is.

The user-facing functions are unchanged. There are no reverse dependencies.

On Windows, a temporary task definition is written to tempdir() and deleted
immediately. A task is created only when the user calls auto_LitFetchR_setup().
No task or API request is created during checks.
