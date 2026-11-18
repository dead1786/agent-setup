"""PreToolUse hook (Claude Code, matcher "Agent|Task"): a subagent must have its model chosen before it starts.

Installed by agent-setup at C:/AI/.agent/hooks/. `guard.py install claude` registers it in ~/.claude/settings.json as
`python -X utf8 C:/AI/.agent/guard.py subagent`, which runs this file unchanged and lets the call through if the file is
gone; `guard.py remove` takes it out again. An owner who already has a hook with this file name keeps theirs only.

Rules, when the AI calls the Agent / Task tool:
- subagent_type == "fork": allowed (a fork always runs on the caller's own model; a model parameter does nothing)
- tool_input has "model": allowed (a model was chosen)
- the subagent type's definition (~/.claude/agents, the project's .claude/agents, ~/.claude/plugins/**/agents) has
  model: in its frontmatter and it is not inherit: allowed (the type itself names a model)
- anything else: blocked once, with a note asking for a model (and effort if needed); the same call with a model passes.
A reminder, not a security line: any error lets the call through (a broken hook must never stop subagents).
The checks are unchanged from the reviewed original; only this header and the wording of the note differ.
"""
import glob
import json
import os
import re
import sys

NAME_OK = re.compile(r"^[A-Za-z0-9_-]+$")
FRONT = re.compile(r"\A---\s*\n(.*?)\n---", re.S)
MODEL = re.compile(r"(?m)^model:\s*(\S+)")


def allow():
    sys.exit(0)


def type_has_model(stype, cwd):
    parts = stype.split(":")
    name = parts[-1]
    plugin = parts[0] if len(parts) > 1 else ""
    if not NAME_OK.match(name) or (plugin and not NAME_OK.match(plugin)):
        return False
    home = os.path.join(os.path.expanduser("~"), ".claude")
    paths = [os.path.join(home, "agents", name + ".md")]
    if cwd:
        paths.append(os.path.join(cwd, ".claude", "agents", name + ".md"))
    if plugin:
        paths += glob.glob(os.path.join(home, "plugins", "**", plugin, "**", "agents", name + ".md"), recursive=True)[:5]
    for path in paths:
        try:
            head = open(path, encoding="utf-8").read(4000)
        except Exception:
            continue
        fm = FRONT.match(head.replace("\r\n", "\n"))
        m = MODEL.search(fm.group(1)) if fm else None
        if m and m.group(1).strip().lower() != "inherit":
            return True
    return False


def main():
    data = json.load(sys.stdin)
    if not isinstance(data, dict) or data.get("tool_name") not in ("Agent", "Task"):
        allow()
    ti = data.get("tool_input")
    if not isinstance(ti, dict):
        allow()
    stype = str(ti.get("subagent_type") or "").strip()
    if stype == "fork" or ti.get("model"):
        allow()
    if stype and type_has_model(stype, str(data.get("cwd") or "")):
        allow()
    msg = (
        "[HOOK:subagent-model] 開子代理前要明確選模型（照模型分級規則省額度）。\n"
        "請在這次 Agent 呼叫加上 model：機械提取／格式化／讀檔整理＝haiku；一般審查／搬運／寫普通 code＝sonnet；"
        "難判斷／設計／debug＝opus。需要的話一併加 effort（low／medium／high）。\n"
        "加上 model 後重送同一個呼叫就會放行；fork 類型與已在定義裡指定模型的子代理類型不受影響。"
    )
    print(json.dumps({"hookSpecificOutput": {"hookEventName": "PreToolUse", "permissionDecision": "deny",
                                             "permissionDecisionReason": msg}}, ensure_ascii=False))
    sys.exit(0)


if __name__ == "__main__":
    try:
        main()
    except SystemExit:
        raise
    except Exception:
        sys.exit(0)
