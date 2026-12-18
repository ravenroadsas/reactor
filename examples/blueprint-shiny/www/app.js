// Menu items can't be download links directly, so the server asks the
// browser to click a hidden Shiny downloadLink.
$(document).on("shiny:connected", function () {
  Shiny.addCustomMessageHandler("click-element", function (id) {
    var el = document.getElementById(id);
    if (el) el.click();
  });
});
