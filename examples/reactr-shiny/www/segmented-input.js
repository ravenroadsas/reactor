// A React component used as a Shiny input, via reactR.
//
// No build step: plain JavaScript using React.createElement (aliased `h`)
// instead of JSX. React itself is supplied by reactR, so nothing here is
// installed with npm.
(function () {
  const h = React.createElement;

  // reactR passes three props to the component:
  //   configuration : the R list given as `configuration =` (here: choices)
  //   value         : the current input value (input$<id> in R)
  //   setValue(v)   : call it to change the value; Shiny then sees the
  //                   new value and reactives depending on it re-run
  function SegmentedInput({ configuration, value, setValue }) {
    return h(
      "div",
      { className: "segmented", role: "radiogroup" },
      configuration.choices.map((choice) =>
        h(
          "button",
          {
            key: choice,
            type: "button",
            role: "radio",
            "aria-checked": choice === value,
            className: choice === value ? "active" : "",
            onClick: () => setValue(choice),
          },
          choice
        )
      )
    );
  }

  // Bind the component to every element with class "segmented-input" and
  // register it as a Shiny input type named "wellprod.segmented".
  reactR.reactShinyInput(".segmented-input", "wellprod.segmented", SegmentedInput);
})();
