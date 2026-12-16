#!/usr/bin/env bash
# The kit's own tests. Needs: bash, git, python3 with PyYAML, yq (mikefarah v4).
#   uv run --no-project --with pyyaml bash tests/test.sh
set -euo pipefail
KIT="$(cd "$(dirname "$0")/.." && pwd)"
TMP="$(mktemp -d)"; trap 'rm -rf "$TMP"' EXIT
pass=0; fail=0
ok()  { pass=$((pass + 1)); printf '  \033[32m✓\033[0m %s\n' "$1"; }
ko()  { fail=$((fail + 1)); printf '  \033[31m✗\033[0m %s\n' "$1"; }
check() { if eval "$2" >/dev/null 2>&1; then ok "$1"; else ko "$1"; fi; }
automodel() { python3 -c 'import yaml,sys; d=yaml.safe_load(open(sys.argv[1])); print(*(a["model"] for a in d["automations"] if a["bot"]==sys.argv[2]))' "$1" "$2"; }  # models of one bot's automations

echo "Shell scripts"
for f in "$KIT"/install/*.sh "$KIT"/squad/*.sh "$KIT"/tests/*.sh; do
  check "bash -n $(basename "$f")" "bash -n '$f'"
done

echo "Local WSL2 install"
check "bootstrap has no Tailscale step" "! grep -qiE 'tailscale|tailnet' '$KIT/install/bootstrap.sh'"
check "bootstrap binds the Orca service to 127.0.0.1" "grep -q '^ORCA_BIND=\"127.0.0.1\"' '$KIT/install/bootstrap.sh' && grep -q -- '--bind \$ORCA_BIND' '$KIT/install/bootstrap.sh'"
check "bootstrap uses its own port, not Orca's default 6768" "grep -q '^ORCA_PORT=\"6770\"' '$KIT/install/bootstrap.sh'"
check "no instruction sends users to 127.0.0.1:6768" "! grep -rIn '127.0.0.1:6768' '$KIT/install' '$KIT/.claude' '$KIT/docs' '$KIT/README.md'"
check "keep-alive script registers and removes a per-user scheduled task" "grep -q 'Register-ScheduledTask' '$KIT/install/wsl-keepalive.ps1' && grep -q 'Unregister-ScheduledTask' '$KIT/install/wsl-keepalive.ps1' && grep -q 'param(' '$KIT/install/wsl-keepalive.ps1'"
check "the install skill uses the keep-alive script and the inwsl helper" "grep -q 'wsl-keepalive.ps1' '$KIT/.claude/skills/install-squad/SKILL.md' && grep -q 'inwsl()' '$KIT/.claude/skills/install-squad/SKILL.md'"
check "bootstrap stops when systemd is not running" "grep -q '/run/systemd/system' '$KIT/install/bootstrap.sh'"
check "bootstrap installs a pinned, checksummed RTK and registers its hook for the orca user" "grep -q '^RTK_VERSION=\"[0-9.]*\"' '$KIT/install/bootstrap.sh' && grep -q '^RTK_SHA256_X64=\"[0-9a-f]\{64\}\"' '$KIT/install/bootstrap.sh' && grep -q '^RTK_SHA256_ARM64=\"[0-9a-f]\{64\}\"' '$KIT/install/bootstrap.sh' && grep -q 'rtk init -g --agent claude --auto-patch' '$KIT/install/bootstrap.sh'"
check "the foreman gives the command to run bootstrap again after an update" "grep -q 'SQUAD_MODEL={{model}} bash {{kit}}/install/bootstrap.sh' '$KIT/squad/bots/foreman/SOUL.md'"
check "shell scripts are forced to LF" "grep -q '^\*\.sh text eol=lf' '$KIT/.gitattributes'"
check "no Tailscale left in the kit's instructions and docs" "! grep -rIiE 'tailscale|tailnet' '$KIT/install' '$KIT/squad' '$KIT/templates' '$KIT/.claude' '$KIT/docs' '$KIT/README.md' '$KIT/SECURITY.md'"
check "update.sh reads from the fork" "grep -q 'KIT_SOURCE:-vnabet-isagri/agentic-squad' '$KIT/squad/update.sh'"
check "the WSL2 docs page is listed on the site" "[ -f '$KIT/docs/wsl2.md' ] && grep -q \"slug: 'wsl2'\" '$KIT/site/src/data/site.mjs'"
W="$TMP/wsl"; mkdir -p "$W"
wslsetup() { WSL_CONF="$1" bash "$KIT/install/wsl-setup.sh" "${@:2}"; }
check "wsl-setup turns on systemd" "wslsetup '$W/a' && grep -qx 'systemd=true' '$W/a'"
check "wsl-setup cuts the distro off from Windows" "grep -A1 '^\[automount\]' '$W/a' | grep -qx 'enabled=false' && grep -A2 '^\[interop\]' '$W/a' | grep -qx 'enabled=false' && grep -qx 'appendWindowsPath=false' '$W/a'"
printf '[user]\ndefault=me\n\n[boot]\nsystemd=false\n' > "$W/b"
check "wsl-setup keeps existing settings and fixes systemd" "wslsetup '$W/b' && grep -qx 'default=me' '$W/b' && grep -qx 'systemd=true' '$W/b' && ! grep -q 'systemd=false' '$W/b'"
check "wsl-setup is idempotent" "cp '$W/b' '$W/b1' && wslsetup '$W/b' && cmp -s '$W/b' '$W/b1'"
check "wsl-setup --no-harden leaves Windows reachable" "wslsetup '$W/c' --no-harden && grep -qx 'systemd=true' '$W/c' && ! grep -q automount '$W/c'"
check "wsl-setup refuses an unknown option" "! wslsetup '$W/d' --nope"
if [ "$(id -u)" -ne 0 ]; then
  check "wsl-setup needs root for the real /etc/wsl.conf" "! env -u WSL_CONF bash '$KIT/install/wsl-setup.sh'"
fi

echo "Render the example project"
mkdir -p "$TMP/ld"; cp -R "$KIT/examples/la-douloureuse/.factory" "$TMP/ld/"
check "render succeeds" "python3 '$KIT/squad/render.py' --project '$TMP/ld' --out '$TMP/out' --clone /home/orca/projects/la-douloureuse --kit /home/orca/agentic-squad"
check "10 bots rendered" "[ \$(ls -d '$TMP'/out/bots/*/ | wc -l) -eq 10 ]"
check "no placeholder left" "! grep -rn '{{' '$TMP/out'"
check "bots write in French" "grep -q 'You write \*\*in French\*\*' '$TMP/out/bots/dev/SOUL.md'"
check "the foreman compares with the repo's own files before asking for a change" "grep -q 'Compare before you ask' '$TMP/out/bots/foreman/SOUL.md' && grep -q 'current file in \`/home/orca/projects/la-douloureuse\`' '$TMP/out/bots/foreman/SOUL.md'"
check "COMMON appended to roles" "grep -q 'Rules shared by the whole squad' '$TMP/out/bots/review/SOUL.md'"
check "foreman has no COMMON" "! grep -q 'Rules shared by the whole squad' '$TMP/out/bots/foreman/SOUL.md'"
check "dev runs every project command" "grep -q 'pnpm install --frozen-lockfile && pnpm check && pnpm test && pnpm build' '$TMP/out/bots/dev/SOUL.md'"
check "project policy wins over the default" "grep -q localStorage '$TMP/out/policy.yaml'"
check "every precheck targets the repo" "python3 -c 'import yaml,sys; d=yaml.safe_load(open(sys.argv[1])); assert all(\"-R yoanbernabeu/la-douloureuse \" in a[\"precheck\"] for a in d[\"automations\"])' '$TMP/out/automations.yaml'"
check "automations parse" "python3 -c 'import yaml,sys; d=yaml.safe_load(open(sys.argv[1])); assert len(d[\"automations\"])==10' '$TMP/out/automations.yaml'"
check "every automation's bot exists" "python3 -c 'import yaml,sys,os; d=yaml.safe_load(open(sys.argv[1])); assert all(os.path.isdir(os.path.join(sys.argv[2],a[\"bot\"])) for a in d[\"automations\"])' '$TMP/out/automations.yaml' '$TMP/out/bots'"

echo "Render the blank template"
mkdir -p "$TMP/tpl"; cp -R "$KIT/templates/.factory" "$TMP/tpl/"
check "template renders" "python3 '$KIT/squad/render.py' --project '$TMP/tpl' --out '$TMP/out2'"
check "default policy used" "grep -q 'stored user data' '$TMP/out2/policy.yaml'"
check "template runs every bot on Sonnet" "python3 -c 'import yaml,sys; d=yaml.safe_load(open(sys.argv[1])); assert len(d[\"automations\"])==10 and {a[\"model\"] for a in d[\"automations\"]}=={\"claude-sonnet-5-5\"}' '$TMP/out2/automations.yaml'"
check "template runs the spec, tests and dev workers on Sonnet at high effort" "for r in spec tests dev; do grep -q -- '--model claude-sonnet-5-5 --effort high --worktree' '$TMP/out2/bots/'\$r/SOUL.md || exit 1; done"
check "template runs release's worker, which only tags, at low effort" "grep -q -- '--model claude-sonnet-5-5 --effort low' '$TMP/out2/bots/release/SOUL.md'"
autoeffort() { python3 -c 'import yaml,sys; d=yaml.safe_load(open(sys.argv[1])); print(*(a.get("effort","-") for a in d["automations"] if a["bot"]==sys.argv[2]))' "$1" "$2"; }  # efforts of one bot's automations
check "template runs the bots that hand work to a worker, and release, at medium effort" "for b in spec tests dev release; do [ \"\$(autoeffort '$TMP/out2/automations.yaml' \$b)\" = medium ] || exit 1; done"
check "template runs the bots that do the work themselves at high effort" "for b in discovery po spec-review review; do [ \"\$(autoeffort '$TMP/out2/automations.yaml' \$b)\" = high ] || exit 1; done && [ \"\$(autoeffort '$TMP/out2/automations.yaml' gatekeeper)\" = 'high high' ]"
check "no effort set, none written" "[ \"\$(autoeffort '$TMP/out/automations.yaml' dev)\" = - ]"
check "optional build step skipped cleanly" "sed -i.bak 's/^  build: .*/  build: \"\"/' '$TMP/tpl/.factory/project.yaml' && python3 '$KIT/squad/render.py' --project '$TMP/tpl' --out '$TMP/out3' && grep -q 'npm ci && npm run lint && npm test\`' '$TMP/out3/bots/dev/SOUL.md'"

echo "Bot prefix"
mkdir -p "$TMP/pre"; cp -R "$KIT/examples/la-douloureuse/.factory" "$TMP/pre/"
printf 'bot_prefix: ld\n' >> "$TMP/pre/.factory/project.yaml"
check "prefixed render succeeds" "python3 '$KIT/squad/render.py' --project '$TMP/pre' --out '$TMP/outp' | grep -q 'foreman: ld-foreman'"
check "every bot is prefixed" "[ \$(ls -d '$TMP'/outp/bots/ld-*/ | wc -l) -eq 10 ]"
check "automations target prefixed bots" "python3 -c 'import yaml,sys,os; d=yaml.safe_load(open(sys.argv[1])); assert all(a[\"bot\"].startswith(\"ld-\") and os.path.isdir(os.path.join(sys.argv[2],a[\"bot\"])) for a in d[\"automations\"])' '$TMP/outp/automations.yaml' '$TMP/outp/bots'"
check "foreman skips itself by its prefixed name" "grep -q 'except \`ld-foreman\`' '$TMP/outp/bots/ld-foreman/SOUL.md'"
sed -i.bak 's/^bot_prefix: ld/bot_prefix: \"Bad Prefix\"/' "$TMP/pre/.factory/project.yaml"
check "rejects an invalid prefix" "! python3 '$KIT/squad/render.py' --project '$TMP/pre' --out '$TMP/outq'"

echo "Large diff threshold"
check "default threshold is 1000" "grep -q 'exceeds 1000 lines' '$TMP/out2/policy.yaml'"
mkdir -p "$TMP/thr"; cp -R "$KIT/examples/la-douloureuse/.factory" "$TMP/thr/"
printf 'large_diff_lines: 1500\n' >> "$TMP/thr/.factory/project.yaml"
check "custom threshold reaches the policy" "python3 '$KIT/squad/render.py' --project '$TMP/thr' --out '$TMP/outt' && grep -q 'exceeds 1500 lines' '$TMP/outt/policy.yaml'"
check "no placeholder left in the policy" "! grep -q '{{' '$TMP/outt/policy.yaml'"
sed -i.bak 's/^large_diff_lines: 1500/large_diff_lines: lots/' "$TMP/thr/.factory/project.yaml"
check "rejects a non-number threshold" "! python3 '$KIT/squad/render.py' --project '$TMP/thr' --out '$TMP/outu'"

echo "Model and effort per bot"
check "by default every automation runs the project model" "python3 -c 'import yaml,sys; d=yaml.safe_load(open(sys.argv[1])); assert {a[\"model\"] for a in d[\"automations\"]}=={\"claude-opus-5-5\"}' '$TMP/out/automations.yaml'"
check "by default workers use the project model" "grep -q -- '--model claude-opus-5-5 --worktree' '$TMP/out/bots/dev/SOUL.md' && grep -q -- '--model claude-opus-5-5\`' '$TMP/out/bots/dev/SOUL.md'"
mkdir -p "$TMP/mod"; cp -R "$KIT/examples/la-douloureuse/.factory" "$TMP/mod/"
profile() { printf 'repo: a/b\nproduct: X\nowner: A\nlanguage: English\nagent: claude\nmodel: m\ncommands: {test: t}\n%b' "$1" > "$TMP/mod/.factory/project.yaml"; }
rendered() { { python3 "$KIT/squad/render.py" --project "$TMP/mod" --out "$TMP/$1" 2>&1 || true; } | grep -q "$2"; }  # render fails with a message containing $2
profile 'worker_model: w-model\nbots:\n  gatekeeper: {model: g-model, effort: max}\n  release: {effort: low}\n'
check "per-bot settings render" "python3 '$KIT/squad/render.py' --project '$TMP/mod' --out '$TMP/outm'"
check "a bot runs its own model" "[ \"\$(automodel '$TMP/outm/automations.yaml' gatekeeper)\" = 'g-model g-model' ]"
check "a bot with only an effort keeps the project model" "[ \"\$(automodel '$TMP/outm/automations.yaml' release)\" = m ]"
check "a bot gets its own effort" "[ \"\$(autoeffort '$TMP/outm/automations.yaml' gatekeeper)\" = 'max max' ] && [ \"\$(autoeffort '$TMP/outm/automations.yaml' release)\" = low ]"
check "an unlisted bot keeps the project model and no effort" "[ \"\$(automodel '$TMP/outm/automations.yaml' dev)\" = m ] && [ \"\$(autoeffort '$TMP/outm/automations.yaml' dev)\" = - ]"
check "workers use worker_model" "for r in dev spec tests; do grep -q -- '--model w-model' '$TMP/outm/bots/'\$r/SOUL.md || exit 1; done"
check "no bot is told to start a worker on a bot model" "! grep -rq -- '--model g-model' '$TMP/outm/bots'"
profile 'bots:\n  foreman: {effort: high}\n'
check "rejects a setting for the foreman, which runs no automation" "rendered outn 'bots names foreman'"
profile 'bots:\n  dev: {effort: turbo}\n'
check "rejects an unknown effort" "rendered oute 'bots must map'"
profile 'bots:\n  dev: {speed: fast}\n'
check "rejects an unknown key" "rendered outf 'bots must map'"
profile 'bots: [dev]\n'
check "rejects bots that is not a mapping" "rendered outo 'bots must map'"
profile 'models:\n  dev: x\n'
check "points the old models: key to bots:" "rendered outp 'now part of'"
profile 'efforts:\n  dev: high\n'
check "points the old efforts: key to bots:" "rendered outq 'now part of'"

echo "Model per worker"
profile 'workers:\n  dev: {model: d-model, effort: max}\n  spec: {effort: low}\n'
check "per-worker settings render" "python3 '$KIT/squad/render.py' --project '$TMP/mod' --out '$TMP/outw'"
check "a worker gets its own model and effort" "grep -q -- '--model d-model --effort max --worktree' '$TMP/outw/bots/dev/SOUL.md'"
check "a worker with only an effort keeps the project model" "grep -q -- '--model m --effort low --worktree' '$TMP/outw/bots/spec/SOUL.md'"
check "an unlisted worker has no effort" "grep -q -- '--model m --worktree' '$TMP/outw/bots/tests/SOUL.md'"
check "the shared rule follows each bot's own worker setting" "grep -q -- '--model d-model --effort max\`' '$TMP/outw/bots/dev/SOUL.md' && grep -q -- '--agent claude --model m\`' '$TMP/outw/bots/po/SOUL.md'"
check "no placeholder left in the workers' bots" "! grep -rn '{{' '$TMP/outw/bots'"
profile 'workers:\n  foreman: {effort: low}\n'
check "rejects a worker setting for the foreman" "{ python3 '$KIT/squad/render.py' --project '$TMP/mod' --out '$TMP/outx' 2>&1 || true; } | grep -q 'workers names foreman'"
profile 'workers:\n  dev: {effort: turbo}\n'
check "rejects an unknown worker effort" "{ python3 '$KIT/squad/render.py' --project '$TMP/mod' --out '$TMP/outy' 2>&1 || true; } | grep -q 'workers must map'"
profile 'workers:\n  dev: {speed: fast}\n'
check "rejects an unknown worker key" "{ python3 '$KIT/squad/render.py' --project '$TMP/mod' --out '$TMP/outz' 2>&1 || true; } | grep -q 'workers must map'"
profile 'workers:\n  dev: {model: ""}\n'
check "rejects an empty worker model" "{ python3 '$KIT/squad/render.py' --project '$TMP/mod' --out '$TMP/outa' 2>&1 || true; } | grep -q 'workers must map'"

echo "Render refuses a broken profile"
mkdir -p "$TMP/bad/.factory"
printf 'repo: not-a-repo\nproduct: X\nowner: A\nlanguage: English\nagent: claude\nmodel: m\ncommands: {test: t}\n' > "$TMP/bad/.factory/project.yaml"
check "rejects a malformed repo" "! python3 '$KIT/squad/render.py' --project '$TMP/bad' --out '$TMP/o4'"
printf 'repo: a/b\nproduct: X\nowner: A\nagent: claude\nmodel: m\ncommands: {test: t}\n' > "$TMP/bad/.factory/project.yaml"
check "rejects a missing language" "! python3 '$KIT/squad/render.py' --project '$TMP/bad' --out '$TMP/o5'"
printf 'repo: a/b\nproduct: X\nowner: A\nlanguage: English\nagent: claude\nmodel: m\n' > "$TMP/bad/.factory/project.yaml"
check "rejects a missing test command" "! python3 '$KIT/squad/render.py' --project '$TMP/bad' --out '$TMP/o6'"
check "no profile, clear error" "{ python3 '$KIT/squad/render.py' --project '$TMP/nothing' --out '$TMP/o7' 2>&1 || true; } | grep -q 'templates/.factory/project.yaml'"

echo "Update the kit"
U="$TMP/upd"; mkdir -p "$U/home/.squad"
(cd "$KIT" && git ls-files -z -co --exclude-standard | xargs -0 tar -cf - ) | { mkdir -p "$U/kit" && tar -xf - -C "$U/kit"; }
cp -R "$U/kit" "$U/new"
echo "$TMP/ld" > "$U/home/.squad/clone"
upd() { SQUAD_HOME="$U/home/.squad" KIT_FROM="$U/new" bash "$U/kit/squad/update.sh" "$@"; }
check "up to date when nothing changed" "upd check | grep -q 'UP TO DATE'"
echo "# changed" >> "$U/new/squad/bots/dev/SOUL.md"
echo "# changed" >> "$U/new/templates/.github/workflows/factory-guard.yml"
printf -- '- A new thing.\n' >> "$U/new/CHANGELOG.md"
upd check > "$U/report.txt" || true
check "check finds the changed bot" "grep -q 'changed squad/bots/dev/SOUL.md' '$U/report.txt'"
check "check lists the repo file to copy" "grep -A1 'Your repo' '$U/report.txt' | grep -q 'factory-guard.yml'"
check "check shows the changelog" "grep -q 'A new thing' '$U/report.txt'"
check "check changes nothing" "upd check >/dev/null && ! grep -q '# changed' '$U/kit/squad/bots/dev/SOUL.md'"
cp -R "$U/new" "$U/broken"; sed -i.bak 's/^REQUIRED = \[/REQUIRED = ["a_new_field", /' "$U/broken/squad/render.py"
{ SQUAD_HOME="$U/home/.squad" KIT_FROM="$U/broken" bash "$U/kit/squad/update.sh" apply || true; } > "$U/blocked.txt" 2>&1
check "blocks a kit that cannot render the profile" "grep -q 'BLOCKED' '$U/blocked.txt' && grep -q 'a_new_field' '$U/blocked.txt'"
check "a blocked update changes nothing" "! grep -q '# changed' '$U/kit/squad/bots/dev/SOUL.md'"
check "apply installs the new kit" "upd apply | grep -q UPDATED && grep -q '# changed' '$U/kit/squad/bots/dev/SOUL.md'"
check "apply keeps a backup" "ls -d '$U'/kit.bak-* && ! grep -q '# changed' '$U'/kit.bak-*/squad/bots/dev/SOUL.md"
check "up to date after apply" "upd check | grep -q 'UP TO DATE'"

echo "factory-guard"
yq '.jobs.guard.steps[1].run' "$KIT/templates/.github/workflows/factory-guard.yml" > "$TMP/guard.sh"
G="$TMP/repo"; git init -q -b main "$G"; cd "$G"
git config user.email t@t; git config user.name t
mkdir -p .factory docs/specs src tests
printf 'paths:\n  specs: docs/specs/\n  tests: tests/\n  protected: [.github/, .factory/]\n' > .factory/project.yaml
git add -A; git commit -qm init; BASE=$(git rev-parse HEAD)
commit() { # role, file
  mkdir -p "$(dirname "$2")"; echo x >> "$2"; git add -A
  git commit -qm "change $2" -m "Factory-Role: $1"
}
guard() { BASE="$BASE" HEAD="$(git rev-parse HEAD)" bash "$TMP/guard.sh"; }
branch() { git checkout -q "$BASE" 2>/dev/null; git checkout -q -B "t$RANDOM"; }

# The PR that adds the profile has none on its base: the guard falls back to the defaults.
git checkout -q -b noprofile "$BASE"; git rm -rq .factory; git commit -qm "no profile"; NOPROF=$(git rev-parse HEAD)
commit dev src/x.js; mkdir -p .factory; printf 'paths: {}\n' > .factory/project.yaml; git add -A; git commit -qm "add profile"
check "PR adding the profile passes" "BASE=$NOPROF HEAD=\$(git rev-parse HEAD) bash '$TMP/guard.sh'"
commit dev tests/x.test.js
check "default lanes apply without a base profile" "! BASE=$NOPROF HEAD=\$(git rev-parse HEAD) bash '$TMP/guard.sh'"

branch; commit spec docs/specs/1-a.md; commit tests tests/a.test.js; commit dev src/a.js
check "allows each role in its lane" "guard"
branch; commit dev tests/a.test.js
check "blocks dev touching tests" "! guard"
branch; commit dev docs/specs/1-a.md
check "blocks dev touching specs (custom folder)" "! guard"
branch; commit dev .github/workflows/ci.yml
check "blocks dev touching a protected path" "! guard"
branch; commit tests src/a.js
check "blocks tests touching code" "! guard"
branch; commit spec specs/1-a.md
check "blocks spec outside the configured folder" "! guard"
# A trailer in its own paragraph, followed by another one (what an attribution line does).
split() { mkdir -p "$(dirname "$2")"; echo x >> "$2"; git add -A; git commit -qm "change $2" -m "Factory-Role: $1" -m "Co-Authored-By: A Bot <bot@example.com>"; }
branch; split spec docs/specs/1-a.md
check "reads the role when another trailer follows after a blank line" "REF=factory/1-a guard"
branch; split dev tests/a.test.js
check "still blocks that role out of its lane" "! REF=factory/1-a guard"
branch; mkdir -p src; echo y >> src/b.js; git add -A; git commit -qm "human change"
check "ignores commits without a role" "guard"
check "allows a roleless code commit on a squad branch" "REF=factory/1-a guard"
plain() { mkdir -p "$(dirname "$1")"; echo y >> "$1"; git add -A; git commit -qm "change $1" ${2:+-m "Factory-Role: $2"}; }
branch; plain tests/a.test.js
check "ignores a roleless tests commit on your own branch" "REF=fix/typo guard"
check "blocks a roleless tests commit on a squad branch" "! REF=factory/1-a guard"
branch; plain docs/specs/1-a.md
check "blocks a roleless spec commit on a squad branch" "! REF=factory/1-a guard"
branch; plain .github/workflows/ci.yml
check "blocks a roleless protected commit on a squad branch" "! REF=factory/1-a guard"
branch; plain tests/a.test.js qa
check "blocks an unknown role touching tests on a squad branch" "! REF=factory/1-a guard"
branch; commit spec docs/specs/1-a.md; commit tests tests/a.test.js; commit dev src/a.js
check "allows each role in its lane on a squad branch" "REF=factory/1-a guard"
# The base branch moved on (your own commit to the tests), and the squad branch caught up with it.
git checkout -q -B moved "$BASE"; plain tests/yours.test.js; MOVED=$(git rev-parse HEAD)
git update-ref refs/remotes/origin/main "$MOVED"
branch; commit dev src/a.js; git merge -q --no-edit "$MOVED"
check "ignores base-branch commits merged into a squad branch" "REF=factory/1-a BASE_REF=main guard"
commit dev tests/a.test.js
check "still blocks dev touching tests after catching up" "! REF=factory/1-a BASE_REF=main guard"
git update-ref -d refs/remotes/origin/main
cd "$KIT"

echo
if [ "$fail" -eq 0 ]; then echo "All $pass checks passed."; else echo "$fail of $((pass + fail)) checks failed."; exit 1; fi
