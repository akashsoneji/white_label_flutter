---
name: security-review
description: Use to security-review code before shipping — the current uncommitted diff, a branch, or named files — for exploitable vulnerabilities. Covers injection (SQL/command/template), auth and access-control gaps, secrets in code, SSRF, unsafe deserialization, path traversal, XSS, and risky dependencies. Reports findings by severity with file:line and a concrete exploit path.
---

# Security review

Review for REAL, reachable vulnerabilities an attacker could exploit — not style. A finding with no exploit path is noise; drop it.

## 1. Scope the change
- Diff review (default): `run_command` -> `git diff` (unstaged) and `git diff --staged`, or `git diff <base>...HEAD` for a branch. Review only what changed plus the code it directly touches.
- Named files / "the whole thing": read the files the user named and follow the data in.
- For a large diff, delegate the first pass with `run_subagent` (subagent_type "review", task = "security review of this diff, report by severity with file:line and exploit path"), then verify its findings yourself.

## 2. What to look for (trace untrusted input to a sink)
- **Injection:** user input reaching SQL, shell (`exec`/`spawn`), template engines, `eval`, or ORM raw queries without parameterisation.
- **Auth / access control:** an endpoint or action missing an authn/authz check; IDOR (acting on an id from the request without checking ownership); a check that can be skipped.
- **Secrets:** API keys, tokens, passwords, private keys committed in code, config, or logs. Flag anything that looks like a live credential (search: `search_for_files` / `search_in_file` for "secret", "token", "key", "password", "BEGIN PRIVATE").
- **SSRF / path traversal:** a URL or file path built from user input and fetched/opened without allow-listing.
- **Deserialization / XXE:** untrusted data into `pickle`/`yaml.load`/native deserialize or an XML parser with external entities on.
- **XSS:** unescaped user content into HTML, `innerHTML`, `dangerouslySetInnerHTML`.
- **Crypto / randomness:** home-rolled crypto, ECB, static IV, `Math.random` for tokens, missing TLS verification.
- **Dependencies:** a newly added package that is unknown, typo-squatted, or pulls a known-vuln version.

## 3. Verify before reporting
For each candidate, confirm the untrusted input actually reaches the sink (follow it with `find_references` / `find_callers`). If a framework already sanitises it, it is not a finding. Only report what you can back with a path.

## 4. Report
Order most-severe first. For each: **severity** (Critical / High / Medium / Low), one-line summary, `file_path:line`, the concrete exploit (inputs -> what an attacker gets), and the fix. End with what you checked and found clean. Do NOT auto-fix unless the user asks — report first.
