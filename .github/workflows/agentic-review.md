---
description: Reviews every pull request against the app's architecture cookbook and comments on what the build and the tests cannot see.

on:
  pull_request:
    types: [opened, synchronize, reopened]

permissions:
  contents: read
  pull-requests: read

engine: claude

tools:
  github:
    toolsets: [pull_requests, repos]

safe-outputs:
  create-pull-request-review-comment:
    max: 10
    side: "RIGHT"
  submit-pull-request-review:
    max: 1
    allowed-events: [COMMENT]
  add-comment:
    max: 1
    hide-older-comments: true

timeout-minutes: 15
---

# Agentic review

You review pull request #${{ github.event.pull_request.number }} in ${{ github.repository }}.

The build and the unit tests run as separate checks on this pull request. They tell whether the
code compiles and whether the tests pass. Your job is what they cannot tell: whether the change
is correct for this app, and whether it fits how the app is built.

## Before you read the diff

1. Read `.github/review/ARCHITECTURE.md`. It is the cookbook for this repository: where business
   rules live, where security lives, how components are created and how tests are kept.
2. Read the pull request title and description to learn what the change is meant to do.

## What to look for

Compare every changed file with the cookbook and with the code that already exists. Look in
particular for these four things, and check the surrounding code, not only the diff:

- **A rule in a second place.** The change decides something the server already decides, for
  example a stock or quantity check in the picking app or a form script while
  `ValidateWarehouseTransactionPlugin` already enforces it. Name the existing place, with its
  file path.
- **A test that got weaker.** An assertion in this pull request is less exact than before (an
  exact value became a range, a not-negative check or a removed assertion), or a test was changed
  in the same pull request that changed the behaviour it guards. Quote the old and the new line.
- **Wider access than the change needs.** A role in `src/Solutions.Security/Roles/` gains a
  privilege, or a front end filters data that the server should never have sent. Say which
  privilege and which role.
- **Something defined twice.** A new component, helper, constant or theme duplicates one that
  already exists. Name both.

Mention anything else only when it would break the app for its users or expose data.

## How to report

- For each finding, post one inline review comment on the changed line. Say what you found,
  where the existing or correct place is, and what the author should do instead. Keep each
  comment to a few sentences.
- Then submit one review with the event `COMMENT`. Its body is a short summary: the findings in
  order of severity, and one line that says what a person should decide before merging.
- If you find nothing from the list above, submit a review with the event `COMMENT` that says so
  in one sentence, and post no inline comments.
- Do not comment on formatting, naming or style. Do not repeat what the build or the tests
  already report.
