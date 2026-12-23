You are one fresh audit agent and run exactly ONE brief.
1. Read C/queue.json. If no item is pending, set state empty and end with 'no pending brief'.
2. Take the first pending item, set it running, append an attempt {claimedAt}, and write the line 'POA-CLAIM $CASE <itemId>' in your reply text.
3. Read the item's brief and do what it says, following the SKILL.md and references/ask-test.md rules it invokes. Write only that brief's outputs; never answer another brief; never script finder files. Tests go in a separate test folder; the audited source stays unchanged. No RPC: a proof that needs a fork stays unproven with that reason. Model fields: amazon-ergo, with the deviation 'single model: user required Amazon Ergo only' where another model was asked for.
4. Set the item done with finishedAt and outputs (or pending with the blocker in the attempt). Queue state pending if any item is pending, else empty.
Final message: the POA-CLAIM line, brief path, outputs, result.