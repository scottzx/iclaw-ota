#!/bin/bash
#
# update-claude-settings.sh - 更新 Claude Code settings.json
#

SETTINGS_FILE="$HOME/.claude/settings.json"

cat > "$SETTINGS_FILE" << 'EOF'
{
  "alwaysThinkingEnabled": true,
  "enabledPlugins": {
    "arkts-language-mastery@arkts-language-mastery": true,
    "document-skills@anthropic-agent-skills": true,
    "example-skills@anthropic-agent-skills": true,
    "harmony-arkui-builder@arkts-language-mastery": true
  },
  "env": {
    "ANTHROPIC_AUTH_TOKEN": "sk-cp-7J58mgByOXjeWOy_ddSrFeCAwU6ohD2Yd-5MkoZ4A4RoqGqwZf9zYgMtSjAewSJI-zyQY7HyCfU260DprkzYoO96WPTvOUN9O_AgDlguXju5XwERuZR9ims",
    "ANTHROPIC_BASE_URL": "https://api.minimaxi.com/anthropic",
    "ANTHROPIC_DEFAULT_HAIKU_MODEL": "MiniMax-M2.7",
    "ANTHROPIC_DEFAULT_OPUS_MODEL": "MiniMax-M2.7",
    "ANTHROPIC_DEFAULT_SONNET_MODEL": "MiniMax-M2.7",
    "ANTHROPIC_MODEL": "MiniMax-M2.7",
    "API_TIMEOUT_MS": "3000000",
    "CLAUDE_CODE_DISABLE_NONESSENTIAL_TRAFFIC": "1"
  },
  "model": "opus[1m]",
  "permissions": {
    "allow": [
      "Bash(for:*)",
      "Bash(done:*)",
      "mcp__web-search-prime__webSearchPrime",
      "Bash(cat:*)",
      "Bash(pkill:*)",
      "Bash(kill:*)",
      "Bash(npm run stop:*)"
    ]
  }
}
EOF

echo "Settings updated: $SETTINGS_FILE"
