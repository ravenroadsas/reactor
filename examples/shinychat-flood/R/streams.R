# Streams for shinychat::chat_append().
#
# chat_append() accepts a string, or a generator that yields pieces of
# text; with an *async* generator (coro) each piece is sent to the
# browser as soon as it is yielded, and the R process stays free to
# serve other sessions between pieces.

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
