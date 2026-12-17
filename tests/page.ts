// The calculator in a browser: the real program, the real page code of
// ../linux-domio and headless Chromium, joined without a kernel between them.
//
//   calculator <-- pipes --> this script <-- DevTools protocol --> domio.ts
//
// SCREENSHOTS=dir also writes pictures. Skipped without Chromium or domio.ts.

import assert from "node:assert/strict";
import { type ChildProcess, spawn } from "node:child_process";
import { existsSync, mkdtempSync, readFileSync, rmSync, writeFileSync } from "node:fs";
import { stripTypeScriptTypes } from "node:module";
import { tmpdir } from "node:os";
import { join } from "node:path";

const ROOT = join(import.meta.dirname, "..");
const DOMIO = process.env.DOMIO_TS ?? join(ROOT, "../linux-domio/page/domio.ts");
const CHROMIUM = process.env.CHROMIUM ?? "/usr/bin/chromium";
const SCREENSHOTS = process.env.SCREENSHOTS;

for (const file of [DOMIO, CHROMIUM]) {
	if (!existsSync(file)) {
		console.log(`page: skipped, there is no ${file}`);
		process.exit(0);
	}
}

// What the page needs besides domio.ts: a pane and a connection to feed.
const PAGE_SCRIPT = `
let feed;
window.connect = () => attachDomio({ listen(port, onConnection) {
	if (port !== 7000) throw new Error("unexpected port " + port);
	const readable = new ReadableStream({ start: (c) => { feed = c; } });
	const writable = new WritableStream({ write: (text) => window.toProgram(text) });
	onConnection({ readable, writable, close() {} });
} }, document.getElementById("pane"));
window.fromProgram = (base64) => feed.enqueue(Uint8Array.from(atob(base64), (c) => c.charCodeAt(0)));
window.programEnded = () => feed.close();
window.part = (id) => document.querySelector(".domio-window").shadowRoot
	.querySelector(".content > div").shadowRoot.getElementById(id);
`;
const SCENE = `
html, body { margin: 0; height: 100%; }
#pane { position: relative; height: 100%; overflow: hidden;
	background: radial-gradient(circle at 70% 20%, #dfe9f5 0 2%, transparent 2.5%),
		linear-gradient(#0b1a33, #30517c 60%, #dbe6f2 60.5%, #b9cbe0); }
`;

class Browser {
	private dir: string;
	private process: ChildProcess;
	private next = 1;
	private calls = new Map<number, { resolve: (v: any) => void; reject: (e: Error) => void }>();
	private buffer = "";
	private session = "";
	onProgramInput = (_text: string) => {};

	constructor(dir: string) {
		this.dir = dir;
		this.process = spawn(CHROMIUM, ["--headless", "--no-first-run", "--disable-gpu", "--hide-scrollbars",
			"--remote-debugging-pipe", `--user-data-dir=${dir}/profile`, "about:blank"],
		{ stdio: ["ignore", "ignore", "ignore", "pipe", "pipe"] });
		(this.process.stdio[4] as NodeJS.ReadableStream).setEncoding("utf8").on("data", (data: string) => {
			const messages = (this.buffer + data).split("\0");
			this.buffer = messages.pop()!;
			for (const message of messages) this.receive(JSON.parse(message));
		});
	}

	private receive(message: any) {
		if (message.method === "Runtime.bindingCalled") this.onProgramInput(message.params.payload);
		if (message.method === "Runtime.exceptionThrown") {
			throw new Error(`in the page: ${JSON.stringify(message.params.exceptionDetails)}`);
		}
		const call = this.calls.get(message.id);
		this.calls.delete(message.id);
		if (message.error) call?.reject(new Error(message.error.message));
		else call?.resolve(message.result);
	}

	call(method: string, params: object = {}): Promise<any> {
		const id = this.next++;
		const message = { id, method, params, ...(this.session && { sessionId: this.session }) };
		(this.process.stdio[3] as NodeJS.WritableStream).write(`${JSON.stringify(message)}\0`);
		return new Promise((resolve, reject) => this.calls.set(id, { resolve, reject }));
	}

	async open(html: string) {
		writeFileSync(`${this.dir}/page.html`, html);
		const { targetInfos } = await this.call("Target.getTargets");
		const page = targetInfos.find((t: any) => t.type === "page");
		const { sessionId } = await this.call("Target.attachToTarget", { targetId: page.targetId, flatten: true });
		this.session = sessionId;
		await this.call("Runtime.enable");
		await this.call("Page.enable");
		await this.call("Runtime.addBinding", { name: "toProgram" });
		await this.call("Page.navigate", { url: `file://${this.dir}/page.html` });
		await this.until("document.readyState === 'complete' && !!window.part");
	}

	async evaluate(expression: string): Promise<any> {
		const { result, exceptionDetails } = await this.call("Runtime.evaluate", { expression, returnByValue: true });
		if (exceptionDetails) throw new Error(`${expression}: ${exceptionDetails.exception?.description}`);
		return result.value;
	}

	async until(expression: string) {
		for (const end = Date.now() + 10000; Date.now() < end;) {
			if (await this.evaluate(expression)) return;
			await new Promise((resolve) => setTimeout(resolve, 10));
		}
		throw new Error(`timeout: ${expression}; main is ${await this.evaluate("part('main')?.textContent")}`);
	}

	size(width: number, height: number) {
		return this.call("Emulation.setDeviceMetricsOverride", { width, height, deviceScaleFactor: 2, mobile: false });
	}

	async click(id: string) {
		const [x, y] = await this.evaluate(`(() => { const b = part("${id}").getBoundingClientRect();
			return [b.x + b.width / 2, b.y + b.height / 2]; })()`);
		for (const type of ["mousePressed", "mouseReleased"]) {
			await this.call("Input.dispatchMouseEvent", { type, x, y, button: "left", clickCount: 1 });
		}
	}

	async key(key: string) {
		const text = key === "Enter" ? "\r" : key.length === 1 ? key : undefined;
		await this.call("Input.dispatchKeyEvent", {
			type: "keyDown", key, text, windowsVirtualKeyCode: { Tab: 9, Enter: 13 }[key],
		});
		await this.call("Input.dispatchKeyEvent", { type: "keyUp", key });
	}

	async screenshot(name: string) {
		if (!SCREENSHOTS) return;
		await new Promise((resolve) => setTimeout(resolve, 200)); // transitions
		const { data } = await this.call("Page.captureScreenshot");
		writeFileSync(join(SCREENSHOTS, `${name}.png`), Buffer.from(data, "base64"));
	}

	close() { this.process.kill(); }
}

async function test(browser: Browser) {
	const shows = async (main: string, note = "") => {
		await browser.until(`part("main")?.textContent === ${JSON.stringify(main)}
			&& part("note").textContent === ${JSON.stringify(note)}`);
	};
	const type = async (keys: string[]) => { for (const key of keys) await browser.key(key); };

	// domio.ts has no imports, so its exports are all there is to remove.
	const code = stripTypeScriptTypes(readFileSync(DOMIO, "utf8")).replace(/^export /gm, "");
	await browser.open(`<!DOCTYPE html><meta charset="utf-8"><style>${SCENE}</style><div id="pane"></div>
		<script>${code}\n${PAGE_SCRIPT}</script>`);
	await browser.size(700, 800);
	await browser.evaluate("connect()");

	const program = spawn("lua", [join(ROOT, "src/main.lua")], { stdio: "pipe" });
	let complaints = "";
	program.stderr.on("data", (data) => { complaints += data; });
	const toProgram: string[] = [];
	browser.onProgramInput = (text) => {
		toProgram.push(text);
		program.stdin.write(text);
	};
	program.stdout.on("data", (data: Buffer) => void browser.evaluate(`fromProgram("${data.toString("base64")}")`));
	const ended = new Promise<number | null>((resolve) => program.on("close", resolve));

	await shows("0");
	await browser.screenshot("empty");

	// With the mouse, then the keyboard without a click in between: Enter must
	// not press the last key again.
	for (const id of ["n1", "n2", "mul", "paren", "n3", "add", "n4"]) await browser.click(id);
	await shows("12 × (3 + 4", "= 84");
	await browser.screenshot("typing");
	await browser.key("Enter");
	await shows("84");
	await type([..."/8"]);
	await browser.key("Enter");
	await shows("10.5");
	await type([..."0.1+0.2="]);
	await shows("0.3");
	await browser.screenshot("result");
	await browser.click("h3");
	await shows("84");
	await type([..."/0", "Enter"]);
	await shows("84 ÷ 0", "Cannot divide by zero");
	await browser.screenshot("error");
	await type(["Escape", ..."99999999999999*99999999999999"]);
	await browser.until(`part("note").textContent === "= 9.9999999999998e27"`);
	await browser.screenshot("long");
	const fits = `["main", "h1", "h2", "h3"].every((id) => {
		const box = part(id).getBoundingClientRect(), range = document.createRange();
		range.selectNodeContents(part(id));
		const text = range.getBoundingClientRect();
		return text.left >= box.left && text.top >= box.top - 4 && text.bottom <= box.bottom + 4;
	})`;
	assert.ok(await browser.evaluate(fits), "two long numbers fit");
	await type([..."*99999999999999=*99999999999999"]);
	await browser.until(`part("h1").textContent.startsWith("…")`);
	assert.ok(await browser.evaluate(fits), "longer texts are cut with a mark");
	await browser.screenshot("longer");

	// Tab reaches it after the title bar and the close button, and the focus is visible.
	await browser.evaluate("document.activeElement.blur()");
	const focused = `part("root").matches(":focus-visible") && getComputedStyle(part("root")).boxShadow !== "none"`;
	for (let i = 0; i < 4 && !await browser.evaluate(focused); i++) await browser.key("Tab");
	assert.ok(await browser.evaluate(focused), "the focus is visible");
	await type(["Escape", "7"]);
	await shows("7");
	await browser.screenshot("focus");

	// On a phone, with half of its height, all is visible and large enough.
	await browser.size(390, 400);
	await type([..."*6"]);
	await shows("7 × 6", "= 42");
	await browser.screenshot("phone");
	const sizes = `[...part("pad").children, part("back")].map((key) => {
		const b = key.getBoundingClientRect();
		return b.width >= 44 && b.height >= 44 && b.left >= 0 && b.right <= innerWidth && b.bottom <= innerHeight;
	}).every(Boolean)`;
	assert.ok(await browser.evaluate(sizes), "all keys are visible and at least 44 px");

	// The close button of the window ends the program, which ends the session.
	await browser.evaluate(`document.querySelector(".domio-window").shadowRoot.querySelector("button").click()`);
	assert.equal(await ended, 0);
	await browser.evaluate("programEnded()");
	assert.equal(toProgram.at(-1), "event close root\n");
	assert.deepEqual(toProgram.filter((line) => !line.startsWith("event ")), [], "no line was refused");
	assert.equal(complaints, "");
}

const dir = mkdtempSync(join(tmpdir(), "calculator-"));
const browser = new Browser(dir);
let status = 0;
try {
	await test(browser);
	console.log("page: passed");
} catch (error) {
	console.error(error);
	status = 1;
}
browser.close();
await new Promise((resolve) => setTimeout(resolve, 300));
rmSync(dir, { recursive: true, force: true, maxRetries: 5 });
process.exit(status);
