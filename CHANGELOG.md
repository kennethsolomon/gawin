# Changelog

All notable changes to Gawin will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/).

## [Unreleased]

### Added
- Initial project scaffolding

### Fixed
- Recurring task sync no longer gets permanently stuck with "Server error 409: duplicate key value violates unique constraint recurring_rules_task_id_key" after removing and re-adding a recurrence — the push path now upserts on the `task_id` natural key (resurrecting any stale soft-deleted remote row) instead of blindly inserting

### Security
- Patched `qs` to 6.15.2 in the MCP server dependencies (GHSA-q8mj-m7cp-5q26, moderate DoS)
