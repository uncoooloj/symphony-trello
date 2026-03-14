# Trello Provider

Symphony can now run against Trello by setting `tracker.provider: trello` in `WORKFLOW.md`.

## Required Trello credentials

- `TRELLO_API_KEY`
- `TRELLO_APP_SECRET`
- `TRELLO_TOKEN`
- `TRELLO_BOARD_ID`
- `TRELLO_WEBHOOK_CALLBACK_URL` when webhook acceleration is enabled

## Board setup

Use the bootstrap task to initialize the configured board:

```bash
mix trello.bootstrap
```

The bootstrap task creates or verifies:

- `Inbox`
- `Triaged`
- `Ready for AI`
- `AI In Progress`
- `Human Review`
- `Done`
- `Blocked`
- `Failed`

And the required custom fields:

- `Repo`
- `Priority`
- `Task Type`
- `Complexity`
- `Execution Mode`
- `Base Branch`
- `Owner Team`
- `PR URL`
- `Run ID`
- `Last Status`

Bootstrap metadata is written to `.symphony/providers/trello-board.json`.

## Runtime behavior

- Cards in `Ready for AI` are queued for dispatch.
- Cards in `AI In Progress` remain active for continuation turns.
- `Human Review`, `Done`, `Blocked`, and `Failed` are non-dispatch states.
- The Trello provider maintains one `## Symphony Workpad` comment per card.

## Webhook acceleration

When `tracker.trello.webhook_callback_url` is configured and `mix trello.bootstrap` has registered the webhook, Trello can trigger early orchestrator refreshes at:

`POST /api/v1/providers/:provider/webhook`

For Trello specifically, set the callback URL to:

`POST /api/v1/providers/trello/webhook`

The endpoint verifies the `X-Trello-Webhook` signature with `TRELLO_APP_SECRET`.
