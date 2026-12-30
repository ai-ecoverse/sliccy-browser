import Foundation
import WebKit

/// WebMCP in WebKit's pages: `window.toolManager`, with which a page
/// registers the tools it offers agents, and `document.modelContext`, with
/// which a page's own agent finds and runs them, as the Web Machine Learning
/// Community Group's draft defines them
/// (https://webmachinelearning.github.io/webmcp/). WebKit has no WebMCP of
/// its own, so a script at the start of every document of a secure context
/// defines the interfaces in the page's world.
///
/// Crest's agents reach a main frame's tools through an entry the script
/// keeps under a name only this launch of Crest knows, which the DevTools
/// port and Crest's agent tools call. A page that finds the entry reaches
/// nothing but its own tools, which it owns anyway.
///
/// Within a page, tools are found in every frame of the page's own origin.
/// A script can't reach into a frame of another origin, so `exposedTo` and
/// `fromOrigins` are checked but reach no further, and a frame that isn't of
/// its page's origin all the way up is refused the `tools` feature, as its
/// `allow` attribute can't be read.
enum BrowserWebMCP {
    // MARK: - Types

    /// The tool an agent names: exactly one registration by its id, the one
    /// registered under a name, or a registration only while it has the name.
    struct ToolReference: Encodable {
        let toolId: String?
        let toolName: String?
    }

    /// What became of a run: `Started`, with the tool it runs, `Completed`
    /// with the tool's answer, `Canceled`, or `Error`, with the exception's
    /// name and what went wrong. The names are the WebMCP DevTools domain's.
    struct Outcome: Decodable {
        enum Status: String, Decodable {
            case started = "Started"
            case completed = "Completed"
            case canceled = "Canceled"
            case error = "Error"
        }

        let status: Status
        let output: String?
        let errorName: String?
        let errorText: String?
        let toolId: String?
        let toolName: String?
    }

    // MARK: - Static Variables

    /// The name the entry goes by in this launch of Crest.
    static let key = "__crestWebMCP" + UUID().uuidString.replacingOccurrences(of: "-", with: "")
    /// How long a page's `waitForToolsUntil()` keeps its tools from agents at
    /// most, for each call.
    static let readinessTimeout = Duration.seconds(10)

    /// The script every document of a page starts with.
    static let pageScript = """
        (() => {
        const KEY = \(json(key));
        const READINESS_TIMEOUT = \(readinessTimeout.components.seconds * 1000);
        \(implementation)
        })();
        void 0;
        """

    // MARK: - Actions - Installation

    /// Defines WebMCP in every document of the pages `controller` serves.
    static func install(in controller: WKUserContentController) {
        controller.addUserScript(
            WKUserScript(source: pageScript, injectionTime: .atDocumentStart, forMainFrameOnly: false, in: .page))
    }

    // MARK: - Actions - Agents

    /// The body of an async function, for the page's world, that answers the
    /// tools the main frame offers agents once the page says they are ready:
    /// those it described in natural language, each with its id, name,
    /// title, description, schemas and annotations. A page without WebMCP
    /// answers none.
    static var listing: String {
        "return globalThis[\(json(key))]?.list() ?? [];"
    }

    /// The body of an async function, for the page's world, that starts run
    /// `invocationID` of the tool `reference` names with `input`, a JSON
    /// object, and answers which tool it started, or how it failed to.
    static func starting(_ reference: ToolReference, input: String, invocationID: String) -> String {
        let named = (try? JSONEncoder().encode(reference)).map { String(decoding: $0, as: UTF8.self) } ?? "{}"
        return """
            const entry = globalThis[\(json(key))];
            if (!entry) return { status: "Error", errorName: "NotFoundError", errorText: "The page offers no tools." };
            return entry.start(\(named), \(json(input)), \(json(invocationID)));
            """
    }

    /// The body of an async function, for the page's world, that waits for
    /// run `invocationID` to settle, and answers its outcome.
    static func settling(_ invocationID: String) -> String {
        """
        const entry = globalThis[\(json(key))];
        if (!entry) return { status: "Error", errorName: "AbortError", errorText: "The page went away." };
        return await entry.settle(\(json(invocationID)));
        """
    }

    /// The body of an async function, for the page's world, that starts run
    /// `invocationID` of the tool `reference` names with `input`, and answers
    /// its outcome once it settles, or how it failed to start.
    static func running(_ reference: ToolReference, input: String, invocationID: String) -> String {
        """
        const started = await (async () => {
        \(starting(reference, input: input, invocationID: invocationID))
        })();
        if (started.status !== "Started") return started;
        return await (async () => {
        \(settling(invocationID))
        })();
        """
    }

    /// The body of an async function, for the page's world, that cancels run
    /// `invocationID`, and answers whether it was running.
    static func cancelling(_ invocationID: String) -> String {
        "return globalThis[\(json(key))]?.cancel(\(json(invocationID))) ?? false;"
    }

    /// The body of an async function, for the page's world, that starts or
    /// stops posting the main frame's tool changes to `handler` as
    /// `{kind: "tools", added, removed}`, and answers the tools it offers
    /// agents now.
    static func watching(handler: String, _ watching: Bool) -> String {
        "return globalThis[\(json(key))]?.watch(\(json(handler)), \(watching)) ?? [];"
    }

    private static func json(_ value: String) -> String {
        let data = (try? JSONEncoder().encode(value)) ?? Data("\"\"".utf8)
        return String(decoding: data, as: UTF8.self)
    }

    // MARK: - Static Variables - Scripts

    /// The interfaces, and the entry agents reach them by. It runs once per
    /// document, before the page's own scripts, so it keeps the built-ins
    /// it relies on before a page can replace them.
    private static let implementation = #"""
        if (!globalThis.isSecureContext || Object.prototype.hasOwnProperty.call(globalThis, KEY)) return;
        const { stringify, parse } = JSON;
        const { defineProperty, freeze } = Object;
        const ownWindow = globalThis;
        const ownOrigin = ownWindow.origin;
        const token = Symbol("Crest.WebMCP");
        const documentID = Math.random().toString(36).slice(2);
        const namePattern = /^[A-Za-z0-9_.-]{1,128}$/;

        // A frame is let use the "tools" feature when it and every frame above it are of the
        // page's origin, which is what its default allowlist of 'self' comes to without an
        // allow attribute; a script can't read one.
        const allowed = (() => {
          try {
            for (let current = ownWindow; current !== current.parent; current = current.parent) {
              if (current.parent.origin !== ownOrigin) return false;
            }
            return ownOrigin !== "null";
          } catch {
            return false;
          }
        })();

        const failure = (name, message) => new DOMException(message, name);
        const rejected = (error) => Promise.reject(error);
        const isObject = (value) => value !== null && (typeof value === "object" || typeof value === "function");

        // Serializing a JavaScript object to a JSON object string.
        const objectString = (value) => {
          const text = stringify(value);
          if (text === undefined) throw new TypeError("The value can't be serialized as JSON.");
          if (!isObject(parse(text))) throw new TypeError("The value must serialize to a JSON object.");
          return text;
        };

        // What a tool's caller receives, as Chrome answers it: a string as it is, anything
        // else as JSON, and what JSON can't say as its own text.
        const resultString = (value) => {
          if (typeof value === "string") return value;
          if (typeof value === "bigint") return String(value);
          return stringify(value) ?? "undefined";
        };

        const trustworthy = (text) => {
          let url;
          try {
            url = new URL(String(text));
          } catch {
            return null;
          }
          const host = url.hostname.replace(/^\[|\]$/g, "");
          const loopback = host === "localhost" || host.endsWith(".localhost") || /^127\./.test(host) || host === "::1";
          const secure = ["https:", "wss:", "file:"].includes(url.protocol) || (["http:", "ws:"].includes(url.protocol) && loopback);
          return secure && url.origin !== "null" ? url.origin : null;
        };

        const origins = (list) => {
          if (list === undefined) return [];
          if (!isObject(list) || typeof list[Symbol.iterator] !== "function") throw new TypeError("Expected a sequence of origins.");
          const parsed = [];
          for (const item of list) {
            const origin = trustworthy(item);
            if (!origin) throw failure("SecurityError", `${String(item)} is not a potentially trustworthy origin.`);
            parsed.push(origin);
          }
          return parsed;
        };

        // An AbortSignal from any frame of the page: each frame has its own AbortSignal, so a
        // same-origin parent's signal is known by what it has rather than by this frame's
        // constructor. A value without a signal's members is refused, as the IDL refuses it.
        const signalOf = (options, member) => {
          const signal = options?.[member];
          if (signal === undefined) return undefined;
          const signalLike = isObject(signal) && typeof signal.aborted === "boolean" && "reason" in signal &&
            typeof signal.addEventListener === "function" && typeof signal.removeEventListener === "function";
          if (!signalLike) throw new TypeError(`${member} must be an AbortSignal.`);
          return signal;
        };

        // Event handler IDL attributes, such as ontoolchange.
        const handlerAttribute = (prototype, type) => {
          const handlers = new WeakMap();
          defineProperty(prototype, `on${type}`, {
            configurable: true,
            enumerable: true,
            get() {
              return handlers.get(this)?.value ?? null;
            },
            set(value) {
              const current = handlers.get(this);
              if (current) this.removeEventListener(type, current.listener);
              handlers.delete(this);
              if (typeof value !== "function") return;
              const listener = (event) => value.call(this, event);
              handlers.set(this, { value, listener });
              this.addEventListener(type, listener);
            },
          });
        };

        const expose = (name, value) => defineProperty(ownWindow, name, { configurable: true, writable: true, value });

        class ToolActivatedEvent extends Event {
          #toolName;
          constructor(type, init = {}) {
            super(type, init);
            this.#toolName = String(init?.toolName ?? "");
          }
          get toolName() {
            return this.#toolName;
          }
        }

        class ToolCancelEvent extends Event {
          #toolName;
          constructor(type, init = {}) {
            super(type, init);
            this.#toolName = String(init?.toolName ?? "");
          }
          get toolName() {
            return this.#toolName;
          }
        }

        // This document's tools by registration, its runs by invocation, and what keeps its
        // tools from being ready.
        const tools = new Map();
        const runs = new Map();
        const settled = new Map();
        // The runs this document asked of others, by invocation, which end with it.
        const outgoing = new Map();
        const watchers = new Set();
        let nextTool = 1;
        let nextRun = 1;
        let pendingReadiness = 0;
        let readinessWaiters = [];
        let active = true;

        // The windows of the page, top first, and the entries of those of this document's
        // origin, which share their tools with it.
        const windows = () => {
          const found = [];
          const visit = (current) => {
            found.push(current);
            for (let index = 0; index < current.frames.length; index += 1) visit(current.frames[index]);
          };
          visit(ownWindow.top);
          return found;
        };
        const entryOf = (other) => {
          try {
            if (other.origin !== ownOrigin) return null;
            return other[KEY] ?? null;
          } catch {
            return null;
          }
        };

        const described = (tool) => ({
          toolId: tool.id,
          name: tool.name,
          title: tool.properties.title ?? undefined,
          description: tool.properties.description,
          inputSchema: parse(tool.properties.inputSchema),
          outputSchema: parse(tool.properties.outputSchema),
          annotations: tool.properties.annotations ?? undefined,
        });

        // Says a tool came or went: to every document of this origin in the page, and to the
        // DevTools clients watching.
        const changed = (tool, added) => {
          const tree = windows().map(entryOf).filter(Boolean);
          for (const entry of tree) entry.toolsChanged();
          if (!tool.properties) return;
          const change = added
            ? { kind: "tools", added: [described(tool)], removed: [] }
            : { kind: "tools", added: [], removed: [{ toolId: tool.id, name: tool.name }] };
          for (const handler of watchers) {
            try {
              ownWindow.webkit.messageHandlers[handler].postMessage(stringify(change));
            } catch {}
          }
        };

        const ready = () => (pendingReadiness === 0 ? Promise.resolve() : new Promise((resolve) => readinessWaiters.push(resolve)));

        // Runs a tool's execute callback for invocation `id`, and answers its outcome.
        const run = (tool, input, id) =>
          new Promise((settle) => {
            const controller = new AbortController();
            runs.set(id, { controller, name: tool.name, settle });
            let answer;
            try {
              answer = Promise.resolve(tool.execute.call(undefined, parse(input), { signal: controller.signal }));
            } catch (error) {
              answer = Promise.reject(error);
            }
            answer.then(
              (value) => {
                if (!runs.delete(id)) return;
                try {
                  settle({ status: "Completed", output: resultString(value) });
                } catch {
                  settle({ status: "Error", errorName: "OperationError", errorText: "The tool's result can't be serialized as JSON." });
                }
              },
              (reason) => {
                if (!runs.delete(id)) return;
                console.warn("A WebMCP tool failed:", reason);
                settle({ status: "Error", errorName: "OperationError", errorText: String(reason?.message ?? reason) });
              },
            );
            manager.dispatchEvent(new ToolActivatedEvent("toolactivated", { toolName: tool.name }));
          });

        const cancel = (id) => {
          const running = runs.get(id);
          if (!running) return false;
          runs.delete(id);
          running.controller.abort();
          manager.dispatchEvent(new ToolCancelEvent("toolcancel", { toolName: running.name }));
          running.settle({ status: "Canceled" });
          return true;
        };

        addEventListener("pagehide", (event) => {
          if (event.persisted) return;
          active = false;
          for (const [id, running] of [...runs]) {
            runs.delete(id);
            running.settle({ status: "Error", errorName: "AbortError", errorText: "The tool's document was unloaded." });
          }
          // A caller that goes cancels what it asked other documents to run.
          for (const [id, entry] of [...outgoing]) {
            outgoing.delete(id);
            entry.cancel(id);
          }
        });

        class ToolManager extends EventTarget {
          constructor(key) {
            if (key !== token) throw new TypeError("Illegal constructor");
            super();
          }

          registerTool(tool, options = {}) {
            let entry;
            try {
              if (!isObject(tool)) throw new TypeError("The tool must be an object.");
              const execute = tool.execute;
              if (typeof execute !== "function") throw new TypeError("The tool's execute must be a function.");
              if (tool.name === undefined) throw new TypeError("The tool needs a name.");
              const name = String(tool.name);
              const given = tool.naturalLanguageProperties;
              if (given !== undefined && !isObject(given)) throw new TypeError("naturalLanguageProperties must be an object.");
              if (options !== undefined && options !== null && !isObject(options)) throw new TypeError("The options must be an object.");
              const exposedTo = options?.exposedTo;
              const signal = signalOf(options, "signal");
              if (!active) return rejected(failure("InvalidStateError", "The document is not fully active."));
              if (!allowed) return rejected(failure("NotAllowedError", "The tools feature is not allowed in this document."));
              const taken = () => [...tools.values()].some((other) => other.name === name);
              if (taken()) return rejected(failure("InvalidStateError", `A tool named ${name} is already registered.`));
              if (!namePattern.test(name)) return rejected(failure("InvalidStateError", `${name} is not a valid tool name.`));
              let properties = null;
              if (given !== undefined) {
                if (given.description === undefined) throw new TypeError("naturalLanguageProperties needs a description.");
                const description = String(given.description);
                if (!isObject(given.inputSchema)) throw new TypeError("naturalLanguageProperties needs an inputSchema object.");
                if (!isObject(given.outputSchema)) throw new TypeError("naturalLanguageProperties needs an outputSchema object.");
                if (description === "") return rejected(failure("InvalidStateError", "A tool's description can't be empty."));
                const annotations = given.annotations;
                if (annotations !== undefined && annotations !== null && !isObject(annotations)) throw new TypeError("annotations must be an object.");
                properties = {
                  title: given.title === undefined ? null : String(given.title).toWellFormed(),
                  description,
                  inputSchema: objectString(given.inputSchema),
                  outputSchema: objectString(given.outputSchema),
                  annotations: annotations == null ? null : {
                    readOnlyHint: !!annotations.readOnlyHint,
                    untrustedContentHint: !!annotations.untrustedContentHint,
                    consequentialHint: !!annotations.consequentialHint,
                    debugging: !!annotations.debugging,
                  },
                };
              }
              if (!active) return rejected(failure("InvalidStateError", "The document is not fully active."));
              if (taken()) return rejected(failure("InvalidStateError", `A tool named ${name} is already registered.`));
              if (signal?.aborted) return rejected(signal.reason);
              entry = { id: `${documentID}.${nextTool++}`, name, properties, execute, exposedTo: origins(exposedTo), signal };
            } catch (error) {
              return rejected(error);
            }
            return new Promise((resolve, reject) => {
              entry.signal?.addEventListener("abort", () => {
                tools.delete(entry.id);
                reject(entry.signal.reason);
                if (active && entry.announced) setTimeout(() => changed(entry, false));
              }, { once: true });
              tools.set(entry.id, entry);
              setTimeout(() => {
                if (tools.has(entry.id)) {
                  entry.announced = true;
                  changed(entry, true);
                }
                resolve(undefined);
              });
            });
          }

          waitForToolsUntil(promise) {
            if (!active) throw failure("InvalidStateError", "The document is not fully active.");
            if (!allowed) throw failure("NotAllowedError", "The tools feature is not allowed in this document.");
            pendingReadiness += 1;
            let released = false;
            const release = () => {
              if (released) return;
              released = true;
              pendingReadiness -= 1;
              if (pendingReadiness > 0) return;
              const waiting = readinessWaiters;
              readinessWaiters = [];
              for (const resolve of waiting) resolve();
            };
            Promise.resolve(promise).then(release, release);
            setTimeout(() => {
              if (!released) console.warn("waitForToolsUntil() timed out before its promise settled.");
              release();
            }, READINESS_TIMEOUT);
          }
        }
        handlerAttribute(ToolManager.prototype, "toolactivated");
        handlerAttribute(ToolManager.prototype, "toolcancel");

        // A tool as getTools() found it: one registration, in the document that made it.
        const toolData = new WeakMap();

        class Tool {
          constructor(key, data) {
            if (key !== token) throw new TypeError("Illegal constructor");
            toolData.set(this, data);
          }

          get name() { return toolData.get(this).name; }
          get title() { return toolData.get(this).title; }
          get description() { return toolData.get(this).description; }
          get inputSchema() { return toolData.get(this).inputSchema; }
          get outputSchema() { return toolData.get(this).outputSchema; }
          get origin() { return toolData.get(this).origin; }
          get annotations() { return toolData.get(this).annotations; }
          get source() {
            const data = toolData.get(this);
            return data.entry.isActive() ? data.window : null;
          }

          execute(inputObject, options = {}) {
            const data = toolData.get(this);
            if (!data) return rejected(new TypeError("Illegal invocation"));
            let input;
            let signal;
            try {
              if (!active) return rejected(failure("InvalidStateError", "The document is not fully active."));
              if (!allowed) return rejected(failure("NotAllowedError", "The tools feature is not allowed in this document."));
              if (inputObject !== undefined && !isObject(inputObject)) throw new TypeError("The input must be an object.");
              input = objectString(inputObject ?? {});
              signal = signalOf(options, "signal");
            } catch (error) {
              return rejected(error);
            }
            if (!data.entry.isActive()) return rejected(failure("InvalidStateError", "The tool's document is gone."));
            if (signal?.aborted) return rejected(signal.reason);
            const id = `${documentID}.call.${nextRun++}`;
            return new Promise((resolve, reject) => {
              let done = false;
              signal?.addEventListener("abort", () => {
                if (done) return;
                done = true;
                outgoing.delete(id);
                reject(signal.reason);
                data.entry.cancel(id);
              }, { once: true });
              setTimeout(() => {
                // A caller that aborted, or went, before the run began never starts it.
                if (done || !active) return;
                outgoing.set(id, data.entry);
                data.entry.run(data.toolId, input, id).then((outcome) => {
                  outgoing.delete(id);
                  if (done) return;
                  done = true;
                  if (outcome.status === "Completed") resolve(outcome.output);
                  else reject(failure(outcome.errorName ?? "AbortError", "The tool's execution failed."));
                });
              });
            });
          }
        }

        class ModelContext extends EventTarget {
          constructor(key) {
            if (key !== token) throw new TypeError("Illegal constructor");
            super();
          }

          getTools(options = {}) {
            try {
              if (!active) return rejected(failure("InvalidStateError", "The document is not fully active."));
              if (!allowed) return rejected(failure("NotAllowedError", "The tools feature is not allowed in this document."));
              if (options !== undefined && options !== null && !isObject(options)) throw new TypeError("The options must be an object.");
              origins(options?.fromOrigins);
            } catch (error) {
              return rejected(error);
            }
            return new Promise((resolve) => {
              setTimeout(() => {
                const found = [];
                for (const entry of windows().map(entryOf).filter(Boolean)) {
                  for (const data of entry.snapshot()) found.push(new Tool(token, data));
                }
                found.sort((a, b) => (a.name < b.name ? -1 : a.name > b.name ? 1 : 0));
                resolve(found);
              });
            });
          }
        }
        handlerAttribute(ModelContext.prototype, "toolchange");

        const manager = new ToolManager(token);
        const context = new ModelContext(token);

        // The entry: what the other documents of this origin in the page, and Crest, reach this
        // one's tools by.
        defineProperty(ownWindow, KEY, {
          configurable: false,
          enumerable: false,
          writable: false,
          value: freeze({
            isActive: () => active,
            snapshot: () =>
              [...tools.values()].map((tool) => ({
                entry: ownWindow[KEY],
                window: ownWindow,
                toolId: tool.id,
                name: tool.name,
                title: tool.properties?.title ?? "",
                description: tool.properties?.description ?? "",
                inputSchema: tool.properties ? parse(tool.properties.inputSchema) : null,
                outputSchema: tool.properties ? parse(tool.properties.outputSchema) : null,
                origin: ownOrigin,
                annotations: tool.properties?.annotations ? { ...tool.properties.annotations } : null,
              })),
            run: (toolId, input, id) => {
              const tool = tools.get(toolId);
              if (!tool || !active) return Promise.resolve({ status: "Error", errorName: "NotFoundError" });
              return run(tool, input, id);
            },
            cancel,
            toolsChanged: () => context.dispatchEvent(new Event("toolchange")),

            // Crest's own, for the main frame: the tools it offers agents, and their runs.
            list: async () => {
              await ready();
              return [...tools.values()].filter((tool) => tool.properties).map(described);
            },
            start: (reference, input, id) => {
              const offered = [...tools.values()].filter((tool) => tool.properties);
              const tool = offered.find((candidate) =>
                (reference.toolId == null || candidate.id === reference.toolId) &&
                (reference.toolName == null || candidate.name === reference.toolName));
              if (!tool) return { status: "Error", errorName: "NotFoundError", errorText: "The page has no such tool now." };
              let text;
              try {
                text = objectString(parse(input));
              } catch (error) {
                return { status: "Error", errorName: "TypeError", errorText: String(error?.message ?? error) };
              }
              settled.set(id, run(tool, text, id));
              return { status: "Started", toolId: tool.id, toolName: tool.name };
            },
            settle: async (id) => {
              const outcome = settled.get(id);
              if (!outcome) return { status: "Error", errorName: "NotFoundError", errorText: "No such run." };
              try {
                return await outcome;
              } finally {
                settled.delete(id);
              }
            },
            watch: async (handler, on) => {
              if (on) watchers.add(handler);
              else watchers.delete(handler);
              return [...tools.values()].filter((tool) => tool.properties).map(described);
            },
          }),
        });

        // Replaceable, as [Replaceable] attributes are, so a page's own toolManager, such as a
        // sloppy-mode `var toolManager = ...`, replaces Crest's rather than being dropped.
        defineProperty(ownWindow, "toolManager", {
          configurable: true,
          enumerable: true,
          get: () => manager,
          set(value) {
            defineProperty(ownWindow, "toolManager", { configurable: true, enumerable: true, writable: true, value });
          },
        });
        const contexts = new WeakMap();
        defineProperty(Document.prototype, "modelContext", {
          configurable: true,
          enumerable: true,
          get() {
            if (this === document) return context;
            if (!contexts.has(this)) contexts.set(this, new ModelContext(token));
            return contexts.get(this);
          },
        });
        expose("ToolManager", ToolManager);
        expose("ModelContext", ModelContext);
        expose("Tool", Tool);
        expose("ToolActivatedEvent", ToolActivatedEvent);
        expose("ToolCancelEvent", ToolCancelEvent);
        """#
}
