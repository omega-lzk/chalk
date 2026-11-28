---
name: ai-kitchen-model-routing
description: Choose the right model and effort for a coding task (plan, build, UI, auth, search, tests, bugs, audit, review) on a subscription plan, and set up Claude Code subagents. No Fable, no API.
---

# AI Kitchen: which model cooks what (no Fable, subscription)

Use this when the user asks which model/effort to use for a coding task, or wants model routing in Claude Code or Codex. Never recommend Fable: where the original menu used the head chef, use Opus 5.5 / GPT-6.2 Sol on a higher effort. The user is on a subscription, not the API: there are no per-token costs, only plan usage limits. Do not quote prices, and do not suggest the advisor feature (it needs the API).

## Two dials: model x effort
Tune effort first; switch model only if the model had full context and was still wrong. Levels: low, medium, high, xhigh, max (Luna also accepts none). In settings.json `effortLevel` accepts low..xhigh (no max).

## Saving usage limit
Cheaper models and lower effort consume less of the plan limit. Use Haiku/Sonnet for light work; keep Opus and xhigh/max for planning, auth & payments, hard bugs and audits. Use max only when stuck.

## The menu (pairs at the same tier)
| Cook | Claude | OpenAI | Best for |
|---|---|---|---|
| Prep cook | Haiku 5.5 | GPT-6 Luna | search, renames, boilerplate |
| Line cook | Sonnet 5.5 | GPT-6.2 Sol | building a planned feature, tests |
| Sous-chef | Opus 5.5 | GPT-6.2 Sol on xhigh | UI, auth & payments, hard bugs, planning, audits, review |

## The 10 orders (Fable-free)
| Task | Claude Code | Codex | Effort |
|---|---|---|---|
| 1 Plan a feature | Opus 5.5 | GPT-6.2 Sol | xhigh |
| 2 Build the feature | Sonnet 5.5 | GPT-6.2 Sol | medium |
| 3 Frontend UI | Opus 5.5 | GPT-6.2 Sol | medium (Sol: xhigh) |
| 4 Auth & payments | Opus 5.5 | GPT-6.2 Sol | xhigh |
| 5 Search the codebase | Haiku 5.5 | GPT-6 Luna | low |
| 6 Renames & boilerplate | Haiku 5.5 | GPT-6 Luna | low (read the diff) |
| 7 Write tests | Sonnet 5.5 | GPT-6.2 Sol | low |
| 8 Nasty bug | Opus 5.5 | GPT-6.2 Sol | max (only when stuck) |
| 9 Security audit | Opus 5.5 | GPT-6.2 Sol | max, then a second review by a different model |
| 10 Code review | Opus 5.5 | GPT-6.2 Sol | high (Sol: xhigh) |

Rules:
- Auth & payments: never use the prep cook. Use Opus/Sol on xhigh plus a review by a different model.
- Code review: never review with the model that wrote the code.
- Mistakes in planning cost the most, so plan at xhigh, then hand the plan to the line cook.

## Claude Code setup
Each subagent pins `model` (haiku, sonnet, opus, full ID, or inherit) and `effort` in frontmatter. The subagents live in `.claude/agents/` (code-searcher, implementer, test-runner, reviewer) and the routing table lives in `CLAUDE.md`.

Useful commands: `/model opus`, `/effort high` (low..xhigh, max, auto), `/model opusplan` (Opus to plan, Sonnet to build).

## How to answer
Given a task, name the cook (model + effort) for Claude Code and Codex in one or two lines, add the reason, and flag the auth/payments and review rules when they apply.
