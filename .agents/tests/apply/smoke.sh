#!/usr/bin/env bash

set -Eeuo pipefail
[[ -z ${TRACE:-} ]] || set -x
unset CDPATH

cleanup_tmpdir=
cleanup_pid=

# ------------------------------------------------------------------------------------------------------------------------
# Helpers
# ------------------------------------------------------------------------------------------------------------------------

cleanup() {
	if [[ -n $cleanup_pid ]]; then
		kill "$cleanup_pid" 2>/dev/null || true
		wait "$cleanup_pid" 2>/dev/null || true
	fi
	[[ -z $cleanup_tmpdir ]] || rm -rf "$cleanup_tmpdir"
}

host_name() {
	local host

	host=$(hostname -f 2>/dev/null || hostname)
	host=${host%%.*}
	printf '%s\n' "$host"
}

write_fake_packages() {
	local bindir=$1

	cat >"$bindir/brew" <<'EOF'
#!/usr/bin/env sh
case "$*" in
"list --formula --full-name -1")
	printf 'git\necylmz/tap/cx\n'
	;;
"list --cask -1")
	printf 'visual-studio-code\n'
	;;
"update" | "upgrade")
	;;
*)
	printf 'unexpected brew command: %s\n' "$*" >&2
	exit 9
	;;
esac
EOF
	cat >"$bindir/bun" <<'EOF'
#!/usr/bin/env sh
case "$*" in
"list -g")
	printf '%s\n' "$HOME/.bun/install/global node_modules (1)" '+-- @scope/pkg@1.0.0'
	;;
*)
	printf 'unexpected bun command: %s\n' "$*" >&2
	exit 9
	;;
esac
EOF
	cat >"$bindir/dpkg-query" <<'EOF'
#!/usr/bin/env sh
printf 'curl\n'
EOF
	cat >"$bindir/flatpak" <<'EOF'
#!/usr/bin/env sh
case "$*" in
"list --app --columns=application")
	printf 'org.example.App\n'
	;;
*)
	printf 'unexpected flatpak command: %s\n' "$*" >&2
	exit 9
	;;
esac
EOF
	cat >"$bindir/gem" <<'EOF'
#!/usr/bin/env sh
case "$*" in
"list --no-versions")
	printf 'rubocop\n'
	;;
"install --user-install --bindir $HOME/.local/bin --no-document standard")
	;;
*)
	printf 'unexpected gem command: %s\n' "$*" >&2
	exit 9
	;;
esac
EOF
	cat >"$bindir/python3" <<'EOF'
#!/usr/bin/env sh
case "$*" in
"-m site --user-site")
	printf '%s\n' "$HOME/.local/lib/python/site-packages"
	;;
*)
	printf 'unexpected python3 command: %s\n' "$*" >&2
	exit 9
	;;
esac
EOF
	cat >"$bindir/scoop" <<'EOF'
#!/usr/bin/env sh
case "$*" in
"list")
	printf 'Name Version Source\nless 1.0 main\n'
	;;
*)
	printf 'unexpected scoop command: %s\n' "$*" >&2
	exit 9
	;;
esac
EOF
	cat >"$bindir/sudo" <<'EOF'
#!/usr/bin/env sh
case "$*" in
"-n env DEBIAN_FRONTEND=noninteractive apt-get update" | "-n env DEBIAN_FRONTEND=noninteractive apt-get upgrade -y")
	;;
*)
	printf 'unexpected sudo command: %s\n' "$*" >&2
	exit 9
	;;
esac
EOF
	cat >"$bindir/systemctl" <<'EOF'
#!/usr/bin/env sh
case "$*" in
"get-default")
	printf 'multi-user.target\n'
	;;
"is-enabled gdm3 sddm lightdm display-manager")
	printf 'enabled\n'
	;;
*)
	exit 1
	;;
esac
EOF
	cat >"$bindir/tool" <<'EOF'
#!/usr/bin/env sh
exit 0
EOF
	cat >"$bindir/uv" <<'EOF'
#!/usr/bin/env sh
case "$*" in
"pip list --python python3 --target $HOME/.local/lib/python/site-packages --format json")
	printf '[{"name":"requests","version":"1.0.0"}]\n'
	;;
"pip install --python python3 --target $HOME/.local/lib/python/site-packages pyyaml")
	;;
"pip install --python python3 --target $HOME/.local/lib/python/site-packages --upgrade pyyaml")
	;;
*)
	printf 'unexpected uv command: %s\n' "$*" >&2
	exit 9
	;;
esac
EOF
	chmod +x "$bindir"/*
}

write_package_repo() {
	local repo=$1

	mkdir -p "$repo/packages"

	cat >"$repo/AGENTS.md" <<'EOF'
---
tilde:
  protocol: tilde/v1
  role: public
---

# Package Apply Smoke
EOF

	cat >"$repo/packages/README.md" <<'EOF'
---
all:
  packages:
    - brew:git
    - brew:ecylmz/tap/cx
    - cask:visual-studio-code
    - deb:curl
    - flatpak:org.example.App
    - gem:rubocop
    - gem:standard
    - github:example/tool
    - npm:@scope/pkg
    - scoop:less
    - skill:github.com/example/skillfoo
    - uv:pyyaml
    - uv:requests
---

# Packages
EOF
}

write_early_private_repo() {
	local repo=$1

	mkdir -p "$repo/home" "$repo/linux"

	cat >"$repo/AGENTS.md" <<'EOF'
---
tilde:
  protocol: tilde/v1
  role: private
  public: ../early-public
---

# Early Private
EOF

	cat >"$repo/home/README.md" <<'EOF'
---
all:
  links:
    AGENTS.md: ~/AGENTS.md
---

# Home
EOF
	touch "$repo/home/AGENTS.md"

	cat >"$repo/linux/README.md" <<'EOF'
---
linux:
  phase: early
---

# Linux

## Configure

```bash
printf 'private\n' >> "$HOME/early-order"
```
EOF
}

write_early_public_repo() {
	local repo=$1

	mkdir -p "$repo/app"

	cat >"$repo/AGENTS.md" <<'EOF'
---
tilde:
  protocol: tilde/v1
  role: public
  private: ../early-private
---

# Early Public
EOF

	cat >"$repo/app/README.md" <<'EOF'
# App

## Configure

```bash
printf 'public\n' >> "$HOME/early-order"
```
EOF
}

write_repo() {
	local repo=$1

	local ajans=${repo%/*}/ajans

	mkdir -p "$ajans/skills/demo" "$ajans/skills/legacy" "$repo/app/foo" "$repo/section"
	printf '# Demo\n' >"$ajans/skills/demo/SKILL.md"
	printf '# Legacy\n' >"$ajans/skills/legacy/SKILL.md"

	cat >"$repo/AGENTS.md" <<'EOF'
---
tilde:
  protocol: tilde/v1
  role: public
---

# Apply Smoke
EOF

	cat >"$repo/app/README.md" <<'EOF'
---
all:
  directories:
    - ~/shared
    - ~/.config/app/cache
  links:
    ../../ajans/skills/:
      - ~/.agents/skills
      - target: ~/.local/bin
        prefix: agent
    foo/:
      target: ~/.local/bin
      prefix: foo
      exclude: [README.md]
    source.txt: ~/.config/app/source.txt
    ~/shared: ~/.config/app/shared
  copies:
    copy.txt: ~/.config/app/copy.txt
  seeds:
    seed.txt: ~/.config/app/seed.txt
  resets:
    reset.txt: ~/.config/app/reset.txt
---

# App
EOF
	printf 'source\n' >"$repo/app/source.txt"
	printf 'copy\n' >"$repo/app/copy.txt"
	printf 'seed\n' >"$repo/app/seed.txt"
	printf 'reset\n' >"$repo/app/reset.txt"
	touch "$repo/app/foo/a" "$repo/app/foo/b" "$repo/app/foo/README.md"

	mkdir -p "$repo/ordered"
	cat >"$repo/ordered/README.md" <<'EOF'
---
all:
  links:
    source.txt: ~/.config/ordered/source.txt
---

# Ordered

## Configure

```bash
[[ -L $HOME/.config/ordered/source.txt ]]
printf 'ordered\n' > "$HOME/ordered-configure"
```
EOF
	printf 'ordered source\n' >"$repo/ordered/source.txt"

	cat >"$repo/section/README.md" <<'EOF'
# Section

## Install

```bash
line ensure "$HOME/.profile" 'export EDITOR=vim'
[[ $(cat "${TILDE_MODULE_DIR:?}/message.txt") = 'module resource' ]]
```

## Post Install

```bash
printf 'post\n' >> "$HOME/post-install"
```

## Configure

```bash
printf 'configure\n' > "$HOME/configure"
```
EOF
	printf 'module resource\n' >"$repo/section/message.txt"
}

write_refresh_plan() {
	local file=$1
	local repo=$2
	local state=$3
	local home=$4
	local host=$5
	local type=$6
	local name=${7:-*}

	ruby - "$file" "$repo" "$state" "$home" "$host" "$type" "$name" <<'RUBY'
require "digest"
require "json"
require "open3"
require "time"

file, repo, state, home, host, type, name = ARGV
stdout, stderr, status = Open3.capture3("git", "-C", repo, "rev-parse", "HEAD")
raise stderr unless status.success?

dirty, stderr, status = Open3.capture3("git", "-C", repo, "status", "--porcelain", "--untracked-files=no")
raise stderr unless status.success?

plan = {
  "schema" => "tilde.plan/v1",
  "generated_at" => Time.now.iso8601,
  "repository" => {
    "role" => "public",
    "path" => repo,
    "commit" => stdout.strip,
    "dirty" => !dirty.empty?
  },
  "target" => {
    "host" => host,
    "platform" => "linux",
    "mode" => "refresh",
    "managed" => false,
    "greedy" => false,
    "level" => "normal",
    "home" => home,
    "state_root" => File.join(state, "tilde")
  },
  "actions" => [
    {
      "id" => "public/linux:package:refresh:#{type}:#{name}",
      "kind" => "package",
      "module_id" => "public/linux",
      "repo_role" => "public",
      "operation" => "refresh",
      "package" => {
        "type" => type,
        "name" => name,
        "value" => "#{type}:#{name}",
        "system" => name == "*"
      }.compact
    }
  ]
}

def canonicalize(value)
  case value
  when Array
    value.map { |item| canonicalize(item) }
  when Hash
    value.keys.map(&:to_s).sort.to_h { |key| [key, canonicalize(value[key])] }
  else
    value
  end
end

content = canonicalize(plan.reject { |key, _value| %w[generated_at plan_id].include?(key) })
plan["plan_id"] = "sha256:#{Digest::SHA256.hexdigest(JSON.generate(content))}"
File.write(file, JSON.pretty_generate(plan))
RUBY
}

write_apt_warning_plan() {
	write_refresh_plan "$1" "$2" "$3" "$4" "$5" deb
}

write_brew_refresh_plan() {
	write_refresh_plan "$1" "$2" "$3" "$4" "$5" brew
}

write_skill_refresh_plan() {
	write_refresh_plan "$1" "$2" "$3" "$4" "$5" skill "$6"
}

# ------------------------------------------------------------------------------------------------------------------------
# Main
# ------------------------------------------------------------------------------------------------------------------------

test_source_cutover() {
	local tilde=$1
	local host=$2
	local fixture=$3

	local commit platform role
	local state_dir=$fixture/state
	local target_home=$fixture/home
	local source_repo=$fixture/home/source
	local legacy_plan=$fixture/legacy.json
	local plan=$fixture/source.json
	local result=$fixture/result.json
	local applied=$fixture/state/tilde/state.yml
	local -a anchors=()

	mkdir -p "$state_dir/tilde" "$source_repo/etc/links" "$source_repo/lib/shared" "$target_home/links"
	touch "$source_repo/lib/shared/item"
	platform=linux
	[[ $(uname -s) != Darwin ]] || platform=macos
	for role in public private; do
		mkdir -p "$target_home/$role/links"
		cat >"$target_home/$role/AGENTS.md" <<-EOF
		---
		tilde:
		  protocol: tilde/v1
		  role: $role
		---
		EOF
		cat >"$target_home/$role/links/README.md" <<-EOF
		---
		all:
		  links:
		    data: ~/links/$role
		---
		EOF
		touch "$target_home/$role/links/data" "$source_repo/etc/links/$role"
		git -C "$target_home/$role" init -q
		git -C "$target_home/$role" add AGENTS.md links
		git -C "$target_home/$role" -c user.name=Test -c user.email=test@example.invalid commit -qm "Initialize $role"
		commit=$(git -C "$target_home/$role" rev-parse HEAD)
		anchors+=("  $role: $commit")
	done
	cat >"$applied" <<-EOF
	protocol: tilde/v1
	public: $target_home/public
	private: $target_home/private
	applied:
	  level: normal
	  platform: $platform
	${anchors[0]}
	${anchors[1]}
	EOF
	cat >"$source_repo/etc/links/README.md" <<-'EOF'
	---
	all:
	  links:
	    public: ~/links/public
	    private: ~/links/private
	    ../../lib/shared/: ~/shared
	---
	EOF
	git -C "$source_repo" init -q
	git -C "$source_repo" add etc lib
	git -C "$source_repo" -c user.name=Test -c user.email=test@example.invalid commit -qm 'Initialize source'
	ln -s "$target_home/public/links/data" "$target_home/links/public"
	ln -s "$target_home/public/links/data" "$target_home/links/private"

	HOME=$target_home XDG_STATE_HOME=$state_dir "$tilde" plan --repo "$target_home/public" --mode repair --host "$host" >"$legacy_plan"
	HOME=$target_home XDG_STATE_HOME=$state_dir "$tilde" plan --repo "$source_repo" --mode repair --host "$host" >"$plan"
	if HOME=$target_home XDG_STATE_HOME=$state_dir "$tilde" apply --plan "$plan" >"$result"; then
		abort "expected migration to preserve a conflicting symlink"
	fi
	[[ $(readlink "$target_home/links/private") = "$target_home/public/links/data" ]] || abort "migration replaced an unmanaged symlink"
	grep -Fqx 'protocol: tilde/v1' "$applied"
	rm -- "$target_home/links/private"
	ln -s "$target_home/private/links/data" "$target_home/links/private"

	HOME=$target_home XDG_STATE_HOME=$state_dir "$tilde" apply --plan "$plan" >"$result"
	for role in public private; do
		[[ $(readlink "$target_home/links/$role") = "$source_repo/etc/links/$role" ]] || abort "migration left an old $role link"
	done
	commit=$(git -C "$source_repo" rev-parse HEAD)
	HOME=$target_home XDG_STATE_HOME=$state_dir "$tilde" status --format json --state-dir "$state_dir/tilde" |
		ruby -rjson -e '
			status = JSON.parse(STDIN.read)
			abort "wrong applied source" unless status.dig("state", "applied", "source") == ARGV.fetch(0)
			abort "wrong source checkout" unless status.dig("repositories", "source", "head") == ARGV.fetch(0)
		' "$commit"

	if HOME=$target_home XDG_STATE_HOME=$state_dir "$tilde" apply --plan "$legacy_plan" >"$result"; then
		abort "a legacy plan must not replace source state"
	fi
	grep -Fq 'source state requires a source plan' "$result"
	grep -Fqx 'protocol: tilde/v2' "$applied"
	[[ $(readlink "$target_home/links/public") = "$source_repo/etc/links/public" ]]

	HOME=$target_home XDG_STATE_HOME=$state_dir "$tilde" plan --repo "$source_repo" --mode repair --host "$host" >"$plan"
	HOME=$target_home XDG_STATE_HOME=$state_dir "$tilde" apply --plan "$plan" >"$result"
	ruby -rjson -e '
		result = JSON.parse(File.read(ARGV.fetch(0)))
		abort "second run changed targets" if result.fetch("results").any? { |action| action.fetch("status") == "changed" }
	' "$result"

	[[ $(readlink "$target_home/shared/item") = "$source_repo/lib/shared/item" ]]
	ruby -pi -e 'sub("../../lib/shared/: ~/shared", "item: ~/shared/item")' "$source_repo/etc/links/README.md"
	git -C "$source_repo" rm -q lib/shared/item
	touch "$source_repo/etc/links/item"
	git -C "$source_repo" add etc
	git -C "$source_repo" -c user.name=Test -c user.email=test@example.invalid commit -qm 'Replace fan-in source'
	HOME=$target_home XDG_STATE_HOME=$state_dir "$tilde" plan --repo "$source_repo" --mode repair --host "$host" >"$plan"
	HOME=$target_home XDG_STATE_HOME=$state_dir "$tilde" apply --plan "$plan" >"$result"
	[[ $(readlink "$target_home/shared/item") = "$source_repo/etc/links/item" ]]
	commit=$(git -C "$source_repo" rev-parse HEAD)

	sed "s/$commit/0000000000000000000000000000000000000000/" "$applied" >"$fixture/missing-anchor.yml"
	mv "$fixture/missing-anchor.yml" "$applied"
	if HOME=$target_home XDG_STATE_HOME=$state_dir "$tilde" plan --repo "$source_repo" --mode repair --host "$host" >"$plan" 2>"$fixture/plan.err"; then
		abort "source planning must stop when the applied commit is unavailable"
	fi
	grep -Fq 'applied commit is unavailable' "$fixture/plan.err"

	printf 'broken: [\n' >"$applied"
	HOME=$target_home XDG_STATE_HOME=$state_dir "$tilde" plan --repo "$source_repo" --mode repair --host "$host" >"$plan"
	printf 'different: [\n' >"$applied"
	if HOME=$target_home XDG_STATE_HOME=$state_dir "$tilde" apply --plan "$plan" >"$result"; then
		abort "repair must preserve a state file that changed after planning"
	fi
	grep -Fqx 'different: [' "$applied"
	HOME=$target_home XDG_STATE_HOME=$state_dir "$tilde" plan --repo "$source_repo" --mode repair --host "$host" >"$plan"
	HOME=$target_home XDG_STATE_HOME=$state_dir "$tilde" apply --plan "$plan" >"$result"
	grep -Fqx 'protocol: tilde/v2' "$applied"
}

main() {
	local apply_json
	local apt_apply_json
	local apt_plan_json
	local brew_apply_json
	local brew_plan_json
	local conflict_apply_json
	local conflict_plan_json
	local early_apply_json
	local early_home
	local early_private_head
	local early_private_plan_json
	local early_private_repo
	local early_public_head
	local early_public_plan_json
	local early_public_repo
	local early_state
	local fake_bin
	local fan_in_apply_json
	local fan_in_plan_json
	local head
	local hanging_apply_err
	local hanging_apply_json
	local hanging_pid
	local hanging_plan_json
	local home
	local host
	local mismatch_apply_err
	local mismatch_plan_json
	local lock_apply_err
	local lock_apply_json
	local lock_fd
	local package_apply_json
	local package_plan_json
	local package_repo
	local plan_json
	local refresh_apply_json
	local refresh_plan_json
	local refresh_state
	local repo
	local script_dir
	local second_apply_json
	local second_plan_json
	local skill_apply_json
	local skill_plan_json
	local skill_root
	local split_apply_json
	local split_home
	local split_private_plan_json
	local split_public_plan_json
	local split_state
	local stale_apply_json
	local stale_plan_json
	local stale_recovery_apply_json
	local state
	local state_failure_apply_json
	local tilde
	local tmpdir
	local uv_apply_json
	local uv_plan_json

	script_dir=$(cd -- "${BASH_SOURCE[0]%/*}" >/dev/null && pwd)
	skill_root=$(cd -- "$script_dir/../../.." >/dev/null && pwd)
	tilde=$skill_root/bin/tilde

	tmpdir=$(mktemp -d)
	cleanup_tmpdir=$tmpdir
	trap cleanup EXIT HUP INT QUIT TERM

	home=$tmpdir/home
	host=$(host_name)
	repo=$home/Dropbox/home
	state=$tmpdir/state
	apply_json=$tmpdir/apply.json
	apt_apply_json=$tmpdir/apt-warning-apply.json
	apt_plan_json=$tmpdir/apt-warning-plan.json
	conflict_apply_json=$tmpdir/conflict-apply.json
	conflict_plan_json=$tmpdir/conflict-plan.json
	early_apply_json=$tmpdir/early-apply.json
	early_home=$tmpdir/early-home
	early_private_head=
	early_private_plan_json=$tmpdir/early-private-plan.json
	early_private_repo=$tmpdir/early-private
	early_public_head=
	early_public_plan_json=$tmpdir/early-public-plan.json
	early_public_repo=$tmpdir/early-public
	early_state=$tmpdir/early-state
	fake_bin=$tmpdir/fake-bin
	fan_in_apply_json=$tmpdir/fan-in-apply.json
	fan_in_plan_json=$tmpdir/fan-in-plan.json
	hanging_apply_err=$tmpdir/hanging-apply.err
	hanging_apply_json=$tmpdir/hanging-apply.json
	hanging_plan_json=$tmpdir/hanging-plan.json
	package_apply_json=$tmpdir/package-apply.json
	package_plan_json=$tmpdir/package-plan.json
	package_repo=$tmpdir/package-repo
	brew_apply_json=$tmpdir/brew-refresh-apply.json
	brew_plan_json=$tmpdir/brew-refresh-plan.json
	mismatch_apply_err=$tmpdir/mismatch-apply.err
	mismatch_plan_json=$tmpdir/mismatch-plan.json
	lock_apply_err=$tmpdir/lock-apply.err
	lock_apply_json=$tmpdir/lock-apply.json
	plan_json=$tmpdir/plan.json
	refresh_apply_json=$tmpdir/refresh-apply.json
	refresh_plan_json=$tmpdir/refresh-plan.json
	refresh_state=$tmpdir/refresh-state
	second_apply_json=$tmpdir/second-apply.json
	second_plan_json=$tmpdir/second-plan.json
	skill_apply_json=$tmpdir/skill-refresh-apply.json
	skill_plan_json=$tmpdir/skill-refresh-plan.json
	split_apply_json=$tmpdir/split-apply.json
	split_home=$tmpdir/split-home
	split_private_plan_json=$tmpdir/split-private-plan.json
	split_public_plan_json=$tmpdir/split-public-plan.json
	split_state=$tmpdir/split-state
	stale_apply_json=$tmpdir/stale-apply.json
	stale_plan_json=$tmpdir/stale-plan.json
	stale_recovery_apply_json=$tmpdir/stale-recovery-apply.json
	state_failure_apply_json=$tmpdir/state-failure-apply.json
	uv_apply_json=$tmpdir/uv-refresh-apply.json
	uv_plan_json=$tmpdir/uv-refresh-plan.json

	mkdir -p "$fake_bin" "$home/Dropbox" "$refresh_state/tilde" "$state/tilde"
	write_fake_packages "$fake_bin"
	write_repo "$repo"
	git -C "$repo" init -q
	git -C "$repo" config user.email smoke@example.invalid
	git -C "$repo" config user.name Smoke
	git -C "$repo" add .
	git -C "$repo" commit -q -m init
	head=$(git -C "$repo" rev-parse HEAD)
	printf 'local environment\n' >"$repo/.envrc"

	write_early_public_repo "$early_public_repo"
	write_early_private_repo "$early_private_repo"
	git -C "$early_public_repo" init -q
	git -C "$early_public_repo" config user.email smoke@example.invalid
	git -C "$early_public_repo" config user.name Smoke
	git -C "$early_public_repo" add .
	git -C "$early_public_repo" commit -q -m init
	git -C "$early_private_repo" init -q
	git -C "$early_private_repo" config user.email smoke@example.invalid
	git -C "$early_private_repo" config user.name Smoke
	git -C "$early_private_repo" add .
	git -C "$early_private_repo" commit -q -m init
	early_public_head=$(git -C "$early_public_repo" rev-parse HEAD)
	early_private_head=$(git -C "$early_private_repo" rev-parse HEAD)
	mkdir -p "$early_home"
	HOME=$early_home XDG_STATE_HOME=$early_state "$tilde" plan --repo "$early_public_repo" --platform linux --host "$host" >"$early_public_plan_json"
	HOME=$early_home XDG_STATE_HOME=$early_state "$tilde" plan --repo "$early_private_repo" --platform linux --host "$host" >"$early_private_plan_json"
	HOME=$early_home XDG_STATE_HOME=$early_state "$tilde" apply --plan "$early_public_plan_json" --plan "$early_private_plan_json" >"$early_apply_json"
	grep -Fxq 'private' "$early_home/early-order"
	grep -Fxq 'public' "$early_home/early-order"
	[[ $(sed -n '1p' "$early_home/early-order") == private ]]
	[[ $(sed -n '2p' "$early_home/early-order") == public ]]

	mkdir -p "$split_home"
	HOME=$split_home XDG_STATE_HOME=$split_state "$tilde" plan --repo "$early_public_repo" --platform linux --host "$host" >"$split_public_plan_json"
	HOME=$split_home XDG_STATE_HOME=$split_state "$tilde" apply --plan "$split_public_plan_json" >"$split_apply_json"
	HOME=$split_home XDG_STATE_HOME=$split_state "$tilde" plan --repo "$early_private_repo" --platform linux --host "$host" >"$split_private_plan_json"
	HOME=$split_home XDG_STATE_HOME=$split_state "$tilde" apply --plan "$split_private_plan_json" >"$split_apply_json"

	SPLIT_STATE_FILE=$split_state/tilde/state.yml PUBLIC_HEAD=$early_public_head PRIVATE_HEAD=$early_private_head ruby -ryaml -e '
		state = YAML.safe_load(File.read(ENV.fetch("SPLIT_STATE_FILE"), encoding: "UTF-8"))
		abort "split apply should preserve public binding" unless state.fetch("public").end_with?("/early-public")
		abort "split apply should write private binding" unless state.fetch("private").end_with?("/early-private")
		abort "split apply should preserve public anchor" unless state.fetch("applied").fetch("public") == ENV.fetch("PUBLIC_HEAD")
		abort "split apply should write private anchor" unless state.fetch("applied").fetch("private") == ENV.fetch("PRIVATE_HEAD")
	'

	rm "$split_state/tilde/state.yml"
	mkdir "$split_state/tilde/state.yml"
	if HOME=$split_home XDG_STATE_HOME=$split_state "$tilde" apply --plan "$split_private_plan_json" >"$state_failure_apply_json"; then
		abort "state write failure should fail apply"
	fi
	STATE_FAILURE_APPLY_JSON=$state_failure_apply_json ruby -rjson -e '
		apply = JSON.parse(File.read(ENV.fetch("STATE_FAILURE_APPLY_JSON"), encoding: "UTF-8"))
		abort "state write failure should not complete" if apply.fetch("completed")
		abort "state write failure should preserve action results" if apply.fetch("results").empty?
		abort "state write failure should report the error" if apply.dig("error", "reason").to_s.empty?
	'
	[[ -d $split_state/tilde/state.yml ]]
	[[ -z $(ls -A "$split_state/tilde/state.yml") ]]

	HOME=$home XDG_STATE_HOME=$refresh_state "$tilde" plan --repo "$repo" --mode refresh --platform linux --host "$host" >"$refresh_plan_json"
	HOME=$home XDG_STATE_HOME=$refresh_state PATH=$fake_bin:$PATH "$tilde" apply --plan "$refresh_plan_json" >"$refresh_apply_json"
	[[ -f $refresh_state/tilde/state.yml ]]
	[[ -L $home/.config/app/source.txt ]]
	grep -Fxq 'post' "$home/post-install"

	REFRESH_APPLY_JSON=$refresh_apply_json REFRESH_STATE_FILE=$refresh_state/tilde/state.yml HEAD=$head ruby -rjson -ryaml -e '
		apply = JSON.parse(File.read(ENV.fetch("REFRESH_APPLY_JSON"), encoding: "UTF-8"))
		abort "refresh apply should complete" unless apply.fetch("completed")
		abort "refresh should run install" unless apply.fetch("results").any? { |result| result.fetch("action_id") == "public/section:section:Install" }
		abort "refresh should run post install" unless apply.fetch("results").any? { |result| result.fetch("action_id") == "public/section:section:Post Install" && result.fetch("status") == "ok" }
		abort "refresh should run configure" unless apply.fetch("results").any? { |result| result.fetch("action_id") == "public/section:section:Configure" }
		state = YAML.safe_load(File.read(ENV.fetch("REFRESH_STATE_FILE"), encoding: "UTF-8"))
		abort "refresh should advance public anchor" unless state.fetch("applied").fetch("public") == ENV.fetch("HEAD")
	'
	rm -rf "$home/.config" "$home/shared"
	rm -f "$home/.profile" "$home/post-install" "$home/configure" "$home/ordered-configure"

	mkdir -p "$home/.config/app"
	printf 'unmanaged\n' >"$home/.config/app/source.txt"
	HOME=$home XDG_STATE_HOME=$state "$tilde" plan --repo "$repo" --platform linux --host "$host" >"$conflict_plan_json"
	if HOME=$home XDG_STATE_HOME=$state "$tilde" apply --plan "$conflict_plan_json" >"$conflict_apply_json"; then
		abort "conflict apply should fail"
	fi
	[[ ! -f $state/tilde/state.yml ]]

	CONFLICT_APPLY_JSON=$conflict_apply_json ruby -rjson -e '
		apply = JSON.parse(File.read(ENV.fetch("CONFLICT_APPLY_JSON"), encoding: "UTF-8"))
		conflict = apply.fetch("results").find { |result| result.fetch("kind") == "link" && result.fetch("status") == "conflict" }
		abort "missing conflict result" unless conflict
	'

	rm -f "$home/.config/app/source.txt"
	ln -s "$repo/app/seed.txt" "$home/.config/app/seed.txt"
	ln -s "$repo/app/reset.txt" "$home/.config/app/reset.txt"
	rm -f "$home/.profile" "$home/post-install" "$home/configure"
	HOME=$home XDG_STATE_HOME=$state "$tilde" plan --repo "$repo" --platform linux --host "$host" >"$plan_json"

	exec {lock_fd}>"$state/tilde/lock"
	flock -n "$lock_fd"
	if HOME=$home XDG_STATE_HOME=$state "$tilde" apply --plan "$plan_json" >"$lock_apply_json" 2>"$lock_apply_err"; then
		printf '%s\n' "lock-busy apply should fail" >&2
		exit 1
	fi
	exec {lock_fd}>&-

	LOCK_APPLY_JSON=$lock_apply_json LOCK_PATH=$state/tilde/lock ruby -rjson -e '
		apply = JSON.parse(File.read(ENV.fetch("LOCK_APPLY_JSON"), encoding: "UTF-8"))
		abort "lock-busy apply should not complete" if apply.fetch("completed")
		abort "lock-busy apply should have no results" unless apply.fetch("results").empty?
		abort "wrong lock-busy reason" unless apply.dig("error", "reason") == "state lock busy"
		abort "wrong lock path" unless apply.dig("error", "lock") == ENV.fetch("LOCK_PATH")
	'
	grep -Fq "state lock busy" "$lock_apply_err"

	# shellcheck disable=SC2016
	PLAN_JSON=$plan_json HANGING_PLAN_JSON=$hanging_plan_json ruby -rjson -rdigest -e '
		def canonicalize(value)
			return value.map { |item| canonicalize(item) } if value.is_a?(Array)
			return value.keys.map(&:to_s).sort.to_h { |key| [key, canonicalize(value[key])] } if value.is_a?(Hash)
			value
		end

		plan = JSON.parse(File.read(ENV.fetch("PLAN_JSON"), encoding: "UTF-8"))
		plan["actions"] = [{
			"id" => "public/test:section:Configure",
			"kind" => "section",
			"module_id" => "public/test",
			"module_name" => "test",
			"phase" => "normal",
			"repo_role" => "public",
			"name" => "Configure",
			"bash_only" => true,
			"bash_blocks" => ["sleep 300"],
			"body" => "```bash\nsleep 300\n```",
			"reason" => nil,
			"conflict" => {"strategy" => "none"}
		}]
		content = canonicalize(plan.reject { |key, _value| %w[generated_at plan_id].include?(key) })
		plan["plan_id"] = "sha256:#{Digest::SHA256.hexdigest(JSON.generate(content))}"
		File.write(ENV.fetch("HANGING_PLAN_JSON"), JSON.pretty_generate(plan))
	'

	HOME=$home XDG_STATE_HOME=$state "$tilde" apply --plan "$hanging_plan_json" >"$hanging_apply_json" 2>"$hanging_apply_err" &
	cleanup_pid=$!
	for _ in {1..100}; do
		grep -Fq 'tilde apply: public/test:section:Configure' "$hanging_apply_err" && break
		sleep 0.05
	done
	grep -Fq 'tilde apply: public/test:section:Configure' "$hanging_apply_err"
	[[ -s $state/tilde/lock ]] || abort "hanging apply should write lock metadata"
	hanging_pid=$cleanup_pid

	HOME=$home XDG_STATE_HOME=$state TILDE_APPLY_STALE_AFTER=0 "$tilde" apply --plan "$plan_json" >"$stale_recovery_apply_json"
	if wait "$hanging_pid"; then
		abort "stale apply should be terminated"
	fi
	cleanup_pid=

	STALE_RECOVERY_APPLY_JSON=$stale_recovery_apply_json HANGING_PID=$hanging_pid ruby -rjson -e '
		apply = JSON.parse(File.read(ENV.fetch("STALE_RECOVERY_APPLY_JSON"), encoding: "UTF-8"))
		abort "stale recovery apply should complete" unless apply.fetch("completed")
		abort "wrong stale lock reason" unless apply.dig("recovery", "reason") == "stale state lock"
		abort "wrong stale lock pid" unless apply.dig("recovery", "pid") == ENV.fetch("HANGING_PID").to_i
		abort "wrong stale lock threshold" unless apply.dig("recovery", "threshold_seconds").zero?
	'

	apply_json=$stale_recovery_apply_json

	[[ -L $home/.config/app/source.txt ]]
	[[ -L $home/.config/app/shared ]]
	[[ -L $home/.agents/skills/demo ]]
	[[ -L $home/.agents/skills/legacy ]]
	[[ $(readlink "$home/.local/bin/agent-demo") == "$home/Dropbox/ajans/skills/demo" ]]
	[[ -L $home/.local/bin/agent-legacy ]]
	[[ $(readlink "$home/.local/bin/foo-a") == "$repo/app/foo/a" ]]
	[[ $(readlink "$home/.local/bin/foo-b") == "$repo/app/foo/b" ]]
	[[ ! -e $home/.local/bin/foo-README.md && ! -L $home/.local/bin/foo-README.md ]]
	[[ -d $home/shared ]]
	[[ -d $home/.config/app/cache ]]
	[[ $(readlink "$home/.agents/skills/demo") == "$home/Dropbox/ajans/skills/demo" ]]
	[[ $(readlink "$home/.config/app/shared") == "$home/shared" ]]
	[[ -L $home/.config/ordered/source.txt ]]
	grep -Fqx 'copy' "$home/.config/app/copy.txt"
	[[ ! -L $home/.config/app/seed.txt ]]
	[[ ! -L $home/.config/app/reset.txt ]]
	grep -Fqx 'seed' "$home/.config/app/seed.txt"
	grep -Fqx 'reset' "$home/.config/app/reset.txt"
	grep -Fqx 'configure' "$home/configure"
	grep -Fqx 'ordered' "$home/ordered-configure"
	grep -Fxq 'post' "$home/post-install"
	grep -Fxq 'export EDITOR=vim' "$home/.profile"
	[[ -f $state/tilde/state.yml ]]

	APPLY_JSON=$apply_json STATE_FILE=$state/tilde/state.yml HEAD=$head ruby -rjson -ryaml -e '
		apply = JSON.parse(File.read(ENV.fetch("APPLY_JSON"), encoding: "UTF-8"))
		abort "apply should complete" unless apply.fetch("completed")
		install = apply.fetch("results").find { |result| result.fetch("module_id") == "public/section" && result.dig("diagnostics", "name") == "Install" }
		abort "install section should be changed by helper JSONL" unless install&.fetch("status") == "changed"
		post = apply.fetch("results").find { |result| result.fetch("module_id") == "public/section" && result.dig("diagnostics", "name") == "Post Install" }
		abort "post install should run after changed install" unless post&.fetch("status") == "ok"
		state = YAML.safe_load(File.read(ENV.fetch("STATE_FILE"), encoding: "UTF-8"))
		abort "wrong protocol" unless state.fetch("protocol") == "tilde/v1"
		abort "wrong public anchor" unless state.fetch("applied").fetch("public") == ENV.fetch("HEAD")
		abort "state must not contain done map" if state.key?("done")
	'

	rm -rf "$home/Dropbox/ajans/skills/legacy"
	printf 'unmanaged\n' >"$home/.local/bin/agent-unmanaged"
	ln -s "$repo/app/source.txt" "$home/.local/bin/unrelated"
	HOME=$home XDG_STATE_HOME=$state "$tilde" plan --repo "$repo" --platform linux --host "$host" >"$fan_in_plan_json"
	FAN_IN_PLAN_JSON=$fan_in_plan_json ruby -rjson -e '
		plan = JSON.parse(File.read(ENV.fetch("FAN_IN_PLAN_JSON"), encoding: "UTF-8"))
		unlink = plan.fetch("actions").find { |action| action.fetch("kind") == "unlink" && action.fetch("target") == "~/.agents/skills/legacy" }
		abort "missing stale external fan-in cleanup" unless unlink
		abort "missing prefixed external fan-in cleanup" unless plan.fetch("actions").any? { |action| action.fetch("kind") == "unlink" && action.fetch("source") == "../../ajans/skills/legacy" && action.fetch("target") == "~/.local/bin/agent-legacy" }
	'
	HOME=$home XDG_STATE_HOME=$state "$tilde" apply --plan "$fan_in_plan_json" >"$fan_in_apply_json"
	[[ ! -L $home/.agents/skills/legacy ]]
	[[ ! -L $home/.local/bin/agent-legacy ]]
	[[ -L $home/.local/bin/agent-demo ]]
	grep -Fxq 'unmanaged' "$home/.local/bin/agent-unmanaged"
	[[ -L $home/.local/bin/unrelated ]]

	printf 'local seed\n' >"$home/.config/app/seed.txt"
	printf 'local reset\n' >"$home/.config/app/reset.txt"
	HOME=$home XDG_STATE_HOME=$state "$tilde" plan --repo "$repo" --platform linux --host "$host" >"$second_plan_json"
	HOME=$home XDG_STATE_HOME=$state "$tilde" apply --plan "$second_plan_json" >"$second_apply_json"

	[[ $(grep -c '^post$' "$home/post-install") -eq 1 ]]
	grep -Fqx 'local seed' "$home/.config/app/seed.txt"
	grep -Fqx 'reset' "$home/.config/app/reset.txt"
	SECOND_APPLY_JSON=$second_apply_json ruby -rjson -e '
		apply = JSON.parse(File.read(ENV.fetch("SECOND_APPLY_JSON"), encoding: "UTF-8"))
		post = apply.fetch("results").find { |result| result.fetch("action_id") == "public/section:section:Post Install" }
		abort "post install should be skipped when install did not change" unless post&.fetch("status") == "skipped"
		seed = apply.fetch("results").find { |result| result.fetch("action_id") == "public/app:seed:seed.txt->~/.config/app/seed.txt" }
		abort "seed should leave existing real target unchanged" unless seed&.fetch("status") == "unchanged"
		reset = apply.fetch("results").find { |result| result.fetch("action_id") == "public/app:reset:reset.txt->~/.config/app/reset.txt" }
		abort "reset should restore drifted target" unless reset&.fetch("status") == "changed"
		link = apply.fetch("results").find { |result| result.fetch("action_id") == "public/app:link:foo/a->~/.local/bin/foo-a" }
		abort "prefixed link should be unchanged on second apply" unless link&.fetch("status") == "unchanged"
	'

	cat >"$repo/app/README.md" <<'EOF'
---
all:
  directories:
    - ~/shared
    - ~/.config/app/cache
  links:
    foo/:
      target: ~/.local/bin
      prefix: custom
      exclude: [README.md, b]
    ~/shared: ~/.config/app/shared
  copies:
    copy.txt: ~/.config/app/copy.txt
  seeds:
    seed.txt: ~/.config/app/seed.txt
  resets:
    reset.txt: ~/.config/app/reset.txt
---

# App
EOF
	git -C "$repo" add app/README.md
	git -C "$repo" commit -q -m remove-source-link
	HOME=$home XDG_STATE_HOME=$state "$tilde" plan --repo "$repo" --mode refresh --platform linux --host "$host" >"$stale_plan_json"

	STALE_PLAN_JSON=$stale_plan_json ruby -rjson -e '
		plan = JSON.parse(File.read(ENV.fetch("STALE_PLAN_JSON"), encoding: "UTF-8"))
		unlink = plan.fetch("actions").find { |action| action.fetch("kind") == "unlink" && action.fetch("target") == "~/.config/app/source.txt" }
		abort "missing stale link removal action" unless unlink
		abort "stale link removal should keep old link value" unless unlink.fetch("link_value").end_with?("/app/source.txt")
		abort "missing cleanup after prefix change" unless plan.fetch("actions").any? { |action| action.fetch("kind") == "unlink" && action.fetch("target") == "~/.local/bin/foo-a" && action.fetch("link_value").end_with?("/app/foo/a") }
	'

	HOME=$home XDG_STATE_HOME=$state PATH=$fake_bin:$PATH "$tilde" apply --plan "$stale_plan_json" >"$stale_apply_json"
	[[ ! -L $home/.config/app/source.txt ]]
	[[ -L $home/.config/app/shared ]]
	[[ ! -L $home/.local/bin/foo-a && ! -L $home/.local/bin/foo-b ]]
	[[ $(readlink "$home/.local/bin/custom-a") == "$repo/app/foo/a" ]]
	[[ ! -e $home/.local/bin/custom-b && ! -L $home/.local/bin/custom-b ]]
	[[ ! -e $home/.local/bin/custom-README.md && ! -L $home/.local/bin/custom-README.md ]]

	STALE_APPLY_JSON=$stale_apply_json ruby -rjson -e '
		apply = JSON.parse(File.read(ENV.fetch("STALE_APPLY_JSON"), encoding: "UTF-8"))
		unlink = apply.fetch("results").find { |result| result.fetch("kind") == "unlink" && result.fetch("action_id").include?("source.txt->~/.config/app/source.txt") }
		abort "missing stale link removal result" unless unlink
		abort "stale link should be removed" unless unlink.fetch("status") == "removed"
	'

	write_package_repo "$package_repo"
	git -C "$package_repo" init -q
	git -C "$package_repo" config user.email smoke@example.invalid
	git -C "$package_repo" config user.name Smoke
	git -C "$package_repo" add .
	git -C "$package_repo" commit -q -m init
	mkdir -p "$home/.agents/skills/skillfoo/.git"
	HOME=$home XDG_STATE_HOME=$state PATH=$fake_bin:$PATH "$tilde" plan --repo "$package_repo" --platform linux --host "$host" >"$package_plan_json"
	HOME=$home XDG_STATE_HOME=$state PATH=$fake_bin:$PATH "$tilde" apply --plan "$package_plan_json" >"$package_apply_json"

	PACKAGE_APPLY_JSON=$package_apply_json HOME_UNDER_TEST=$home ruby -rjson -e '
		apply = JSON.parse(File.read(ENV.fetch("PACKAGE_APPLY_JSON"), encoding: "UTF-8"))
		packages = apply.fetch("results").select { |result| result.fetch("kind") == "package" }
		abort "expected all package types" unless packages.length == 13
		cx = packages.find { |result| result.fetch("action_id") == "public/packages:package:install:brew:ecylmz/tap/cx" }
		abort "missing cx result" unless cx
		abort "tap formula should be unchanged" unless cx.fetch("status") == "unchanged"
		pyyaml = packages.find { |result| result.fetch("action_id") == "public/packages:package:install:uv:pyyaml" }
		abort "missing pyyaml result" unless pyyaml
		abort "pyyaml should install" unless pyyaml.fetch("status") == "ok"
		expected = ["uv", "pip", "install", "--python", "python3", "--target", File.join(ENV.fetch("HOME_UNDER_TEST"), ".local", "lib", "python", "site-packages"), "pyyaml"]
		command = pyyaml.dig("diagnostics", "commands", 0, "command")
		abort "pyyaml target mismatch: #{command.inspect}" unless command == expected
		standard = packages.find { |result| result.fetch("action_id") == "public/packages:package:install:gem:standard" }
		abort "missing standard gem result" unless standard
		abort "standard gem should install" unless standard.fetch("status") == "ok"
		expected = ["gem", "install", "--user-install", "--bindir", File.join(ENV.fetch("HOME_UNDER_TEST"), ".local", "bin"), "--no-document", "standard"]
		command = standard.dig("diagnostics", "commands", 0, "command")
		abort "standard gem bindir mismatch: #{command.inspect}" unless command == expected
		changed = [pyyaml, standard]
		bad = packages.reject { |result| changed.include?(result) || result.fetch("status") == "unchanged" }
		abort "installed packages should be unchanged: #{bad.inspect}" unless bad.empty?
		ran = packages.reject { |result| changed.include?(result) }.select { |result| result.fetch("diagnostics").key?("commands") }
		abort "package install commands should not run when inventory says present: #{ran.inspect}" unless ran.empty?
	'

	write_refresh_plan "$uv_plan_json" "$repo" "$state" "$home" "$host" uv pyyaml
	HOME=$home XDG_STATE_HOME=$state PATH=$fake_bin:$PATH "$tilde" apply --plan "$uv_plan_json" >"$uv_apply_json"

	UV_APPLY_JSON=$uv_apply_json HOME_UNDER_TEST=$home ruby -rjson -e '
		apply = JSON.parse(File.read(ENV.fetch("UV_APPLY_JSON"), encoding: "UTF-8"))
		result = apply.fetch("results").fetch(0)
		abort "uv refresh should succeed" unless result.fetch("status") == "ok"
		expected = ["uv", "pip", "install", "--python", "python3", "--target", File.join(ENV.fetch("HOME_UNDER_TEST"), ".local", "lib", "python", "site-packages"), "--upgrade", "pyyaml"]
		command = result.dig("diagnostics", "commands", 0, "command")
		abort "uv refresh command mismatch: #{command.inspect}" unless command == expected
	'

	mkdir -p "$home/.agents/skills/badskill/.git"
	write_skill_refresh_plan "$skill_plan_json" "$repo" "$state" "$home" "$host" "github.com/example/badskill"
	if HOME=$home XDG_STATE_HOME=$state PATH=$fake_bin:$PATH "$tilde" apply --plan "$skill_plan_json" >"$skill_apply_json"; then
		abort "invalid skill checkout refresh should fail"
	fi

	SKILL_APPLY_JSON=$skill_apply_json ruby -rjson -e '
		apply = JSON.parse(File.read(ENV.fetch("SKILL_APPLY_JSON"), encoding: "UTF-8"))
		result = apply.fetch("results").fetch(0)
		abort "skill refresh should return notok" unless result.fetch("status") == "notok"
		command = result.dig("diagnostics", "command")
		abort "skill refresh should report git status command" unless command&.include?("status")
	'

	write_brew_refresh_plan "$brew_plan_json" "$repo" "$state" "$home" "$host"
	ruby -rjson - "$brew_plan_json" "$mismatch_plan_json" <<'RUBY'
require "digest"
require "json"

source, target = ARGV
plan = JSON.parse(File.read(source, encoding: "UTF-8"))
plan["repository"]["role"] = "private"
plan["target"]["greedy"] = true

def canonicalize(value)
  case value
  when Array
    value.map { |item| canonicalize(item) }
  when Hash
    value.keys.map(&:to_s).sort.to_h { |key| [key, canonicalize(value[key])] }
  else
    value
  end
end

content = canonicalize(plan.reject { |key, _value| %w[generated_at plan_id].include?(key) })
plan["plan_id"] = "sha256:#{Digest::SHA256.hexdigest(JSON.generate(content))}"
File.write(target, JSON.pretty_generate(plan))
RUBY
	if HOME=$home XDG_STATE_HOME=$state PATH=$fake_bin:$PATH "$tilde" apply --plan "$brew_plan_json" --plan "$mismatch_plan_json" >/dev/null 2>"$mismatch_apply_err"; then
		abort "expected mixed greedy plans to fail"
	fi
	grep -Fq "plan target greedy mismatch" "$mismatch_apply_err"
	HOME=$home XDG_STATE_HOME=$state PATH=$fake_bin:$PATH "$tilde" apply --plan "$brew_plan_json" >"$brew_apply_json"

	BREW_APPLY_JSON=$brew_apply_json ruby -rjson -e '
		apply = JSON.parse(File.read(ENV.fetch("BREW_APPLY_JSON"), encoding: "UTF-8"))
		abort "apply should expose greedy target flag" if apply.fetch("greedy")
		result = apply.fetch("results").fetch(0)
		abort "brew refresh should pass" unless result.fetch("status") == "ok"
		commands = result.dig("diagnostics", "commands")
		abort "brew update and upgrade should run" unless commands.map { |run| run.fetch("command") } == [%w[brew update], %w[brew upgrade]]
	'

	cat >"$fake_bin/sudo" <<'EOF'
#!/usr/bin/env sh
case "$*" in
"-n env DEBIAN_FRONTEND=noninteractive apt-get update")
	printf 'W: Failed to fetch https://example.invalid stable InRelease\n' >&2
	printf 'W: Some index files failed to download. They have been ignored, or old ones used instead.\n' >&2
	exit 0
	;;
*)
	printf 'unexpected sudo command: %s\n' "$*" >&2
	exit 9
	;;
esac
EOF
	chmod +x "$fake_bin/sudo"
	write_apt_warning_plan "$apt_plan_json" "$repo" "$state" "$home" "$host"
	if HOME=$home XDG_STATE_HOME=$state PATH=$fake_bin:$PATH "$tilde" apply --plan "$apt_plan_json" >"$apt_apply_json"; then
		abort "deferred apt apply should fail"
	fi

	APT_APPLY_JSON=$apt_apply_json ruby -rjson -e '
		apply = JSON.parse(File.read(ENV.fetch("APT_APPLY_JSON"), encoding: "UTF-8"))
		result = apply.fetch("results").fetch(0)
		abort "apt warning should defer" unless result.fetch("status") == "deferred"
		abort "wrong apt warning reason" unless result.dig("diagnostics", "reason") == "apt update incomplete"
		commands = result.dig("diagnostics", "commands")
		abort "apt upgrade should not run after incomplete update" unless commands.length == 1
	'

	test_source_cutover "$tilde" "$host" "$tmpdir/source-cutover"
	echo "apply smoke ok"
}

main "$@"
