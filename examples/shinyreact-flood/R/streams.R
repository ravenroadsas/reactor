# Streaming over Shiny's websocket, without a chat component.
#
# shinyreact has no chat widget, so app.R sends each piece of an answer to
# the browser itself, with send_message(); the React side appends it.
# A coro async generator yields the pieces; between pieces the R process
# is free to serve other sessions.

# A promise that resolves after `secs` (lets Shiny flush between pieces).
delay <- function(secs) promises::promise(function(resolve, reject) later::later(function() resolve(TRUE), secs))

# The rule-based answer is computed instantly; streaming it word by word is
# only to show the streaming UI (a real model streams as it generates).
word_stream <- coro::async_generator(function(text) {
  for (w in regmatches(text, gregexpr("\\S+\\s*", text))[[1]]) {
    await(delay(0.02))
    yield(w)
  }
})

# Send every piece of `gen` to the browser as a "chat_chunk" message.
# Returns a promise of the full text.
pipe_stream <- coro::async(function(session, nonce, gen) {
  full <- ""
  for (piece in await_each(gen)) {
    full <- paste0(full, piece)
    shinyreact::send_message(session, "chat_chunk", list(nonce = nonce, text = piece))
  }
  full
})
