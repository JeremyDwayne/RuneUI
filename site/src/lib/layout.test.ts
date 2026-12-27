import { expect, test } from "vitest";
import { readLayout } from "./layout";

test("a layout reads as boxes in percent, with a name on the parts worth one that are large enough for it", () => {
  expect(readLayout("player 340 620 130 70;boss 0 0 10 10;tracker -20 1000 50 40;")).toEqual([
    { style: "left:34%;top:62%;width:13%;height:7%", label: "You" },
    { style: "left:0%;top:0%;width:1%;height:1%", label: "" },
    { style: "left:-2%;top:100%;width:5%;height:4%", label: "" },
  ]);
  expect(readLayout("")).toEqual([]);
});

test("a part named like something every object has gets no name", () => {
  expect(readLayout("valueOf 0 0 900 900;constructor 0 0 900 900;").map(({ label }) => label)).toEqual(["", ""]);
});
