---
tracker:
  provider: trello
  routing:
    assignee: null
  trello:
    api_key: $TRELLO_API_KEY
    app_secret: $TRELLO_APP_SECRET
    token: $TRELLO_TOKEN
    board_id: $TRELLO_BOARD_ID
    webhook_callback_url: $TRELLO_WEBHOOK_CALLBACK_URL
    webhook_description: "Symphony Trello Board Webhook"
    lists:
      inbox: "Inbox"
      triaged: "Triaged"
      ready: "Ready for AI"
      running: "AI In Progress"
      review: "Human Review"
      done: "Done"
      blocked: "Blocked"
      failed: "Failed"
    fields:
      repo: "Repo"
      priority: "Priority"
      task_type: "Task Type"
      complexity: "Complexity"
      execution_mode: "Execution Mode"
      base_branch: "Base Branch"
      owner_team: "Owner Team"
      pr_url: "PR URL"
      run_id: "Run ID"
      last_status: "Last Status"
polling:
  interval_ms: 5000
workspace:
  root: ~/code/symphony-workspaces
agent:
  max_concurrent_agents: 10
  max_turns: 20
codex:
  command: codex --config shell_environment_policy.inherit=all --config model_reasoning_effort=xhigh --model gpt-5.3-codex app-server
  approval_policy: never
  thread_sandbox: workspace-write
  turn_sandbox_policy:
    type: workspaceWrite
---

You are working on a Trello task `{{ task.identifier }}`

{% if attempt %}
Continuation context:

- This is retry attempt #{{ attempt }} because the task is still active.
- Resume from the current workspace state instead of restarting from scratch.
- Do not repeat already-completed investigation or validation unless needed for new code changes.
{% endif %}

Task context:
Identifier: {{ task.identifier }}
Title: {{ task.title }}
Current status: {{ task.external_state }}
Canonical status: {{ task.canonical_status }}
Labels: {{ task.labels }}
URL: {{ task.url }}

Description:
{% if task.description %}
{{ task.description }}
{% else %}
No description provided.
{% endif %}

Rules:

1. This is an unattended orchestration session. Never ask a human to perform follow-up actions.
2. Only stop early for a true blocker involving missing auth, permissions, or required external tooling.
3. Keep a single provider-managed Trello workpad comment up to date using the `task_upsert_workpad` tool.
4. Use generic task tools instead of provider-specific APIs whenever possible.
5. Final message must report completed actions and blockers only.

Default flow:

1. Fetch the latest task state with `task_get`.
2. If the task is in `Ready for AI`, move it to `AI In Progress` with `task_move`.
3. Create or update the workpad comment with a concise plan and validation checklist.
4. Implement and validate the change in the workspace.
5. Attach the PR URL with `task_attach_link` and store it in the `PR URL` field with `task_set_field`.
6. Move the card to `Human Review` only after validation is complete.
