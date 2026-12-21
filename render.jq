# Turns Claude's structured output into a GitHub review.
# Args: $repo, $sha
#   $inline:  attach findings to lines of the diff
#   $approve: approvals allowed (off for forks, whose text could trick Claude)
#   $own:     talusbot opened the PR, so GitHub only lets it comment
def badge: {critical: "🔴 Critical", major: "🟠 Major", minor: "🟡 Minor"}[.];
def rank: {critical: 0, major: 1, minor: 2}[.];
def cell: gsub("\\s*\\n\\s*"; " ") | gsub("\\|"; "\\|");
def where: if .line > 0 then "\(.file):\(.line)" else .file end;
def link: "[`\(where)`](https://github.com/\($repo)/blob/\($sha)/\(.file | split("/") | map(@uri) | join("/"))\(if .line > 0 then "#L\(.line)" else "" end))";
def fold($title): "<details>\n<summary>\($title)</summary>\n\n\(.)\n\n</details>";
def fix: if .fix != "" then "\n\n" + (.fix | fold("💡 Suggested fix")) else "" end;
def attached: $inline and .line > 0;

(.findings | sort_by(.severity | rank)) as $f
| {
    commit_id: $sha,
    event: (if $own then "COMMENT"
            elif .verdict == "request_changes" then "REQUEST_CHANGES"
            elif .verdict == "approve" and $approve then "APPROVE"
            else "COMMENT" end),
    comments: [$f[] | select(attached) | {
      path: .file, line, side: "RIGHT",
      body: "**\(.severity | badge)** · **\(.title)**\n\n\(.details)\(fix)"
    }],
    body: ([
      (if .verdict == "request_changes" then "## 🛑 Changes requested"
       elif .verdict == "approve" then "## ✅ \(if $approve then "Approved" else "Looks good" end)"
       else "## 💬 Reviewed with comments" end),
      .summary,
      (if ($f | length) > 0 then
        "### Findings\n\n| Severity | Issue | Location |\n|---|---|---|\n"
        + ($f | map("| \(.severity | badge) | \(.title | cell) | \(link) |") | join("\n"))
       else empty end),
      ($f[] | select(attached | not)
        | "\(.severity | badge): \(.title | gsub("<"; "&lt;"))" as $title
        | "\(link)\n\n\(.details)\(fix)" | fold($title)),
      (if (.changes | length) > 0 then
        "| File | Change |\n|---|---|\n"
        + (.changes | map("| `\(.file)` | \(.summary | cell) |") | join("\n"))
        | fold("📂 Walkthrough")
       else empty end),
      (if ($f | length) > 0 then
        "````text\nCheck each finding against the current code and fix the valid ones.\n\n"
        + ($f | map("- \(where): \(.title). \(.details | gsub("\\s*\\n\\s*"; " "))") | join("\n"))
        + "\n````"
        | fold("🤖 Prompt for AI agents")
       else empty end),
      "---\n<sub>Reviewed `\($sha[:7])` · comment `/review` to run again\(if ($f | length) > 0 then ", or `@talusbot fix these` to have them fixed" else "" end)</sub>"
    ] | join("\n\n"))
  }
