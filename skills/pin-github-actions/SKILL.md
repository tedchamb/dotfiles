---
name: pin-github-actions
description: Pins each action in a repository's GitHub Actions workflows to the full commit SHA of the action's latest release, with the release's version in a comment at the end of the line. Use when adding or changing the uses line of a workflow step, when asked to update, upgrade or pin actions, or when a workflow refers to an action by a tag or branch.
---

# Pin GitHub Actions to their latest releases

Every `uses:` line that names an action on GitHub should name the full 40-character
commit SHA of that action's latest release, with the release's tag in a comment at the
end of the line:

```yaml
- uses: actions/checkout@3d3c42e5aac5ba805825da76410c181273ba90b1 # v7.0.1
```

A tag or branch can be moved to other code; a commit SHA can't. The comment says which
release it is.

## Steps

1. Find the `uses:` lines in the workflows and in any composite actions:

   ```bash
   git grep -nE '^[[:space:]]*(-[[:space:]]+)?uses:[[:space:]]' -- '.github/workflows/*.yml' '.github/workflows/*.yaml' '*action.yml' '*action.yaml'
   ```

   Leave local actions (`uses: ./path`) and container images (`uses: docker://...`) as
   they are.

2. For each action, the repository is the first two parts of its name:
   `github/codeql-action/init` comes from `github/codeql-action`. Find the repository's
   latest release from the redirect of its releases page:

   ```bash
   curl -fsSI -o /dev/null -w '%{redirect_url}\n' https://github.com/OWNER/REPO/releases/latest | sed -n 's#.*/releases/tag/##p'
   ```

   This and the next step use github.com's own pages and git, not the GitHub API, so they
   need no sign-in and work for organizations whose API access needs single sign-on.

   The latest release isn't always a version of the action. `github/codeql-action`'s, for
   example, is a CodeQL bundle (`codeql-bundle-...`). When the tag doesn't look like the
   action's versions, use its newest version tag instead:

   ```bash
   git ls-remote --tags --sort=-v:refname https://github.com/OWNER/REPO 'v*' | grep -v '\^{}' | head -n 5
   ```

   If the repository has no releases, say so, and ask which tag to use.

3. Find the commit the tag points to. An annotated tag is listed twice, and its `^{}` line
   is the commit, so take the last line:

   ```bash
   git ls-remote https://github.com/OWNER/REPO "refs/tags/TAG" "refs/tags/TAG^{}" | sort -k2 | tail -n 1 | cut -f1
   ```

4. Rewrite each line as `uses: OWNER/REPO[/PATH]@SHA # TAG`. Keep its indentation and
   leading `- `, and replace any comment that's already at the end of the line. Pin every
   use of the same action to the same release.

5. When the new release is a new major version, read its release notes, at
   `https://github.com/OWNER/REPO/releases/tag/TAG`, for changes to the inputs, outputs or
   behavior the workflow relies on. Update the step to match, or say what needs a
   decision.

6. Check that every remaining action is pinned. This prints nothing when they all are:

   ```bash
   git grep -nE '^[[:space:]]*(-[[:space:]]+)?uses:[[:space:]]' -- '.github/workflows/*.yml' '.github/workflows/*.yaml' '*action.yml' '*action.yaml' |
     grep -vE 'uses:[[:space:]]*["'\'']?(\./|docker://)' | grep -vE '@[0-9a-f]{40}["'\'']? # [^ ]+[[:space:]]*$'
   ```

7. Report each action's old reference and its new release, and any major version changes.
