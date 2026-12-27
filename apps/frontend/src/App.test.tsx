import { cleanup, render, screen } from "@testing-library/react";
import { afterEach, expect, test, vi } from "vitest";
import { App } from "./App";

afterEach(() => {
  cleanup();
  vi.unstubAllGlobals();
});

test("shows the backend info", async () => {
  const fetchMock = vi.fn(async () =>
    Response.json({ service_name: "backend", message: "Hello", api_version: "v1.0.0" }),
  );
  vi.stubGlobal("fetch", fetchMock);
  render(<App />);
  expect(await screen.findByText("Hello")).toBeTruthy();
  expect(screen.getByText("backend v1.0.0")).toBeTruthy();
  expect(fetchMock).toHaveBeenCalledWith("/api/v1/info", expect.anything());
});

test("shows an error when the backend fails", async () => {
  vi.stubGlobal("fetch", vi.fn(async () => new Response(null, { status: 502 })));
  render(<App />);
  expect((await screen.findByRole("alert")).textContent).toContain("unavailable");
});
