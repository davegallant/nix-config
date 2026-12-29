# Global instructions for Codex and opencode, joined into one AGENTS.md. Claude links the
# whole home/instructions directory instead, including the Claude-only voice.md.
{ pkgs }:
pkgs.concatText "AGENTS.md" [
  ../instructions/links.md
  ../instructions/commits.md
  ../instructions/reviews.md
  ../instructions/hop.md
  ../instructions/forgejo.md
]
