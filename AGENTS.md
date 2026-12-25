# Rules for coding agents

## After every pull request opens, run greploop

This is not optional, and it applies to every pull request, however small.

1. Open the pull request into `main` from the owner's account.
2. Run the `greploop` skill on it. If you do not have the skill, do the same steps by hand:
	1. Wait for Greptile's review of the newest commit.
	2. Read the code behind each comment. Greptile can be wrong.
	3. Fix the valid comments, and test the fix. For the others, say why nothing changes.
	4. Reply to each comment, and then resolve it.
	5. Push, and start again.
3. Stop when Greptile approves the newest commit, no comment is open, and every GitHub check passes. After 5 rounds, stop anyway and report what is left.

**Never merge.** Tell the owner that the pull request is ready, and wait for a clear yes.

## Commits and pull requests

- Start each title with the ticket, for example `POOP-016: Let people change their name`.
- Write `Closes #N` only if every "Done when" item in the issue is met. Otherwise write `Refs #N`, and list what is missing.
- Do not credit an AI tool anywhere: no co-author line, and no "Generated with" line.
- The repository is public. Never commit secrets, personal details, or paths from your computer.
