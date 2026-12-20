#!/usr/bin/env bash

# One comparison per profile. Emit only the name, state, helper flag and shared
# install argument, never the machine's own server settings.
mcpServerReport() {
  local root=$1 config=$2 mode=$3
  if [[ ! -s "$config" ]]; then config=/dev/null; fi
  jq -rs --slurpfile shared "$root/mcp/servers.json" --arg root "$root" --arg mode "$mode" '
    if (length == 0 and input_filename == "/dev/null") then [{}]
    elif length != 1 or (.[0] | type) != "object" then error("invalid profile") else . end
    | (.[0].mcpServers // {}) as $have
    | $shared[0] | to_entries[]
    | select($mode == "claude" or .value.headersHelper == null)
    | (if $mode != "claude" then .value + {tools: ["*"]}
       elif .value.headersHelper then .value | .headersHelper |= ($root + "/" + .
         | if test("^[A-Za-z0-9_./-]+$") then . else @sh end)
       else .value end) as $wanted
    | $have[.key] as $current
    | (if $current == null then "missing"
       elif $current == $wanted or ($mode == "copilot-install" and $current.url == $wanted.url)
         then "shared" else "own" end) as $state
    | [.key, $state,
       (if .key == "github" and (($current.headersHelper // "") | endswith("/mcp/github-headers.sh"))
        then "gh" else "-" end),
       (if $mode == "claude" then ($wanted | tojson) else $wanted.url end)]
    | join("\t")' "$config" 2> /dev/null
}
