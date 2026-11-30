---
name: asking-a-web-chat-ai
description: Use when a session sends a prompt to a web chat AI (ChatGPT, Kimi, Consensus, Jenni and similar) in Chrome and has to wait for and read the answer, or when such a session seems stuck "waiting" on an answer that may already be there.
---

# Asking a web chat AI (Chrome)

Getting a second opinion from another model through its web UI is cheap, but two facts cause missed answers:
- **The chat does not follow the answer.** The thread stays scrolled where it was while the reply grows below, so a screenshot looks unchanged and the session keeps waiting.
- **Page markers change.** Sites drop attributes such as `data-message-author-role` or a `stop-button` test id without notice. Match on aria-labels and text, and re-check with `find` when a marker returns nothing.

## Steps

0. **Open short.** The first prompt of every discussion is 1-3 lines and asks for references. Go deeper in later turns.
1. **Send.** Write the prompt to a file. Copy it to the clipboard right before pasting (`pbcopy < file` on macOS, `clip < file` on Windows), because the clipboard is shared with the user. Focus the input with `find` ("message input box") and its ref, not remembered coordinates. Paste and press Return. Some sites (e.g. Kimi) turn a long paste (over ~4000 bytes) into an attachment: then type one line such as "Please follow the request in the attached file." and send.
2. **Wait with page reads, never screenshots.** Between checks, do other work; don't sleep in the foreground. The answer is done when both hold:
   - no button has the aria-label `Stop` (ChatGPT; other sites may have none to check);
   - the answer text has the same length on two reads about 10 s apart.

   ```js
   const p=[...document.querySelectorAll('[class*="prose"]')]; [[...document.querySelectorAll('button')].some(b=>b.getAttribute('aria-label')==='Stop'), (p.at(-1)?.innerText||document.body.innerText).length]
   ```
3. **Read the whole answer.**
   - **ChatGPT:** scroll the thread container to the bottom (`el.scrollTop = el.scrollHeight`), `find` the last "Copy" button, click its ref, then save the clipboard to a file (`pbpaste > raw.md` on macOS, `powershell -command Get-Clipboard > raw.md` on Windows). This gives the full markdown.
   - **Other sites:** store the text in a page variable, then read it in slices of at most 900 characters; the javascript tool cuts its output at about 1000.
   - Done when the saved text ends where the answer ends, with no `Stop` button left on the page.
4. **Screenshot only to see layout**, and scroll the thread to the bottom first.
5. **Save and label** the raw answer next to its prompt, with the tool, model, mode and date, and label it "<Tool> review · proposed": it is input for a decision, not a decision.

## Common mistakes

| Mistake | Fix |
|---|---|
| Waiting on a screenshot that "hasn't changed" | Read the text length (step 2) |
| A selector from an old note returns 0 | `find` the control by purpose, then use its ref |
| Pasting the user's clipboard into the chat | Copy the prompt again right before pasting |
| A tab that fell out of the tab group can't be closed | Tell the user it is still open |
