# Rules for coding agents

## Run greploop after every pull request opens, and after every push to it

This is not optional, and it applies to every pull request and every push, however small. Do not wait for the owner to ask.

1. Open the pull request into `main` from the owner's account.
2. Run the `greploop` skill on it. If you do not have the skill, do the same steps by hand:
	1. Wait for Greptile's review of the newest commit. If none comes within 30 minutes, ask once with the comment `@greptileai review`. If none comes 30 minutes after that, stop and report it.
	2. Read the code behind each comment. Greptile can be wrong.
	3. Fix the valid comments, and test the fix. For the others, say why nothing changes.
	4. Reply to every Greptile comment, and then resolve it yourself. If a valid comment needs work outside this pull request, open an issue, link it in the reply, and then resolve the comment.
	5. If you changed something, push, and start again. If you did not, there is nothing new to review, so go to step 3 below.
3. The pull request is ready when all of these are true for the newest commit: Greptile reviewed it, no comment is open, and every GitHub check passes.
4. Stop when it is ready, or after 5 rounds.

If it is ready, tell the owner. If it is not, say "not ready", and list each failed check, open comment, or missing review.

**Never merge.** Wait for a clear yes from the owner.

## Commits and pull requests

- Start each title with the ticket, for example `POOP-016: Let people change their name`.
- Write `Closes #N` only if every "Done when" item in the issue is met. Otherwise write `Refs #N`, and list what is missing.
- Do not credit an AI tool anywhere: no co-author line, and no "Generated with" line.
- The repository is public. Never commit secrets, personal details, or paths from your computer.
