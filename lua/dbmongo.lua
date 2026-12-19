--- MongoDB results for vim-dadbod, shown like MongoDB Compass.
---
--- Queries run through mongosh --eval --json (see plugins/database.lua). wrap()
--- rewrites the query so cursors print their first page of documents, and
--- render() turns the JSON into a foldable tree with shell-style values.
local M = {}

local PAGE_SIZE = 20
local ns = vim.api.nvim_create_namespace("dbmongo")

-- --json can't print a cursor (find, aggregate), so read a page out of it.
local EPILOGUE = [[
var __nvimOut = __nvimResult;
if (__nvimResult && typeof __nvimResult.hasNext === "function" && typeof __nvimResult.next === "function") {
  var __nvimDocs = [];
  while (__nvimDocs.length < %d && __nvimResult.hasNext()) __nvimDocs.push(__nvimResult.next());
  __nvimOut = { __nvimCursor: true, more: __nvimResult.hasNext(), documents: __nvimDocs };
}
__nvimOut]]

--- Capture the value of the query's last statement so cursors can be paged.
--- Anything that isn't plain JavaScript ending in an expression (`use db`,
--- `show collections`, a declaration) runs unchanged.
---@param script string
---@return string
function M.wrap(script)
    local ok, parser = pcall(vim.treesitter.get_string_parser, script, "javascript")
    if not ok then
        return script
    end
    local root = parser:parse()[1]:root()
    if root:has_error() then
        return script
    end
    local last
    for i = root:named_child_count() - 1, 0, -1 do
        local child = root:named_child(i)
        if child:type() ~= "comment" then
            last = child
            break
        end
    end
    local expr = last and last:type() == "expression_statement" and last:named_child(0)
    if not expr then
        return script
    end
    local _, _, stmt_start = last:start()
    local _, _, expr_start = expr:start()
    local _, _, expr_end = expr:end_()
    return script:sub(1, stmt_start)
        .. "var __nvimResult = ("
        .. script:sub(expr_start + 1, expr_end)
        .. ");\n"
        .. EPILOGUE:format(PAGE_SIZE)
end

local function text(node, src)
    return vim.treesitter.get_node_text(node, src)
end

local function decode(node, src)
    return vim.json.decode(text(node, src))
end

---@return { key: string, value: TSNode }[]
local function members(obj, src)
    local out = {}
    for child in obj:iter_children() do
        if child:type() == "pair" then
            out[#out + 1] =
                { key = decode(child:field("key")[1], src), value = child:field("value")[1] }
        end
    end
    return out
end

local function member(obj, src, key)
    for _, m in ipairs(members(obj, src)) do
        if m.key == key then
            return m.value
        end
    end
end

local function elements(arr)
    local out = {}
    for child in arr:iter_children() do
        if child:named() and child:type() ~= "comment" then
            out[#out + 1] = child
        end
    end
    return out
end

--- Extended JSON wrappers in mongosh's shell syntax, as Compass shows them.
---@return string?
local function ejson(node, src)
    if node:type() ~= "object" then
        return
    end
    local m = members(node, src)
    if #m ~= 1 or m[1].key:sub(1, 1) ~= "$" then
        return
    end
    local key, value = m[1].key, m[1].value
    local function fields()
        local f = {}
        for _, p in ipairs(value:type() == "object" and members(value, src) or {}) do
            f[p.key] = decode(p.value, src)
        end
        return f
    end
    if key == "$oid" then
        return ("ObjectId('%s')"):format(decode(value, src))
    elseif key == "$date" then
        local inner = value:type() == "string" and ("'%s'"):format(decode(value, src))
            or ejson(value, src)
        return inner and ("ISODate(%s)"):format(inner)
    elseif key == "$numberLong" then
        return ("Long('%s')"):format(decode(value, src))
    elseif key == "$numberDecimal" then
        return ("Decimal128('%s')"):format(decode(value, src))
    elseif key == "$numberDouble" or key == "$numberInt" then
        return tostring(decode(value, src))
    elseif key == "$binary" then
        local f = fields()
        return ("Binary('%s', %s)"):format(f.base64 or "", f.subType or "00")
    elseif key == "$regularExpression" then
        local f = fields()
        return ("/%s/%s"):format(f.pattern or "", f.options or "")
    elseif key == "$timestamp" then
        local f = fields()
        return ("Timestamp({ t: %s, i: %s })"):format(f.t, f.i)
    elseif key == "$minKey" then
        return "MinKey()"
    elseif key == "$maxKey" then
        return "MaxKey()"
    end
end

local SCALAR_HL = {
    string = "@string",
    number = "@number",
    ["true"] = "@boolean",
    ["false"] = "@boolean",
    null = "@constant.builtin",
}

--- Append a line built from { text, highlight? } chunks; returns its line number.
local function add(st, indent, chunks)
    local line = string.rep(" ", indent)
    for _, chunk in ipairs(chunks) do
        if chunk[2] then
            st.hls[#st.hls + 1] = { #st.lines, #line, #line + #chunk[1], chunk[2] }
        end
        line = line .. chunk[1]
    end
    st.lines[#st.lines + 1] = line
    return #st.lines
end

local function render_value(st, indent, key, node, src)
    local chunks = key and { { key, "@property" }, { ": " } } or {}
    local kind = node:type()
    local special = ejson(node, src)
    if special then
        chunks[#chunks + 1] = { special, "@constant" }
        add(st, indent, chunks)
    elseif kind == "object" or kind == "array" then
        local items = {}
        if kind == "object" then
            for _, m in ipairs(members(node, src)) do
                items[#items + 1] = { m.key, m.value }
            end
        else
            for i, e in ipairs(elements(node)) do
                items[#items + 1] = { tostring(i - 1), e }
            end
        end
        local label = kind == "object" and "Object" or "Array"
        chunks[#chunks + 1] =
            { #items == 0 and label .. " (empty)" or ("%s (%d)"):format(label, #items), "@type" }
        local start = add(st, indent, chunks)
        for _, item in ipairs(items) do
            render_value(st, indent + 2, item[1], item[2], src)
        end
        if #items > 0 then
            st.folds[#st.folds + 1] = { start, #st.lines }
        end
    else
        chunks[#chunks + 1] = { text(node, src), SCALAR_HL[kind] }
        add(st, indent, chunks)
    end
end

local function render_fields(st, indent, obj, src, skip)
    for _, m in ipairs(members(obj, src)) do
        if not (skip and skip[m.key]) then
            render_value(st, indent, m.key, m.value, src)
        end
    end
end

local function render_documents(st, docs, src)
    for i, doc in ipairs(docs) do
        add(st, 0, {})
        local header = { { ("#%d"):format(i), "Title" } }
        local id = doc:type() == "object" and member(doc, src, "_id")
        if id then
            header[#header + 1] = { "  " }
            header[#header + 1] = { ejson(id, src) or text(id, src):gsub("%s+", " "), "@constant" }
        end
        local start = add(st, 0, header)
        if doc:type() == "object" then
            render_fields(st, 2, doc, src)
        else
            render_value(st, 2, nil, doc, src)
        end
        st.folds[#st.folds + 1] = { start, #st.lines }
    end
end

local function is_error(node, src)
    local name, message =
        node:type() == "object" and member(node, src, "name"), member(node, src, "message")
    return name
        and message
        and name:type() == "string"
        and message:type() == "string"
        and decode(name, src):match("Error$") ~= nil
end

--- Draw the result in `buf`. Without `src` it reads the buffer, which holds
--- mongosh's JSON; output that isn't JSON (a print(), a connection error) is
--- left as it is.
---@param buf integer
---@param src? string JSON to show instead, e.g. jq output
---@param filter? string jq filter that produced `src`
function M.render(buf, src, filter)
    local from_file = src == nil
    src = src or table.concat(vim.api.nvim_buf_get_lines(buf, 0, -1, false), "\n")
    local ok, parser = pcall(vim.treesitter.get_string_parser, src, "json")
    if not ok then
        return
    end
    local root = parser:parse()[1]:root()
    local value = root:named_child(0)
    if root:has_error() or root:named_child_count() ~= 1 then
        return
    end

    local st = { lines = {}, hls = {}, folds = {} }
    local json, foldlevel = src, 0
    if filter then
        add(st, 0, {
            { "jq ", "Comment" },
            { filter, "Special" },
            { "   <leader>jq to change, empty to reset", "Comment" },
        })
    end

    local docs, more
    if value:type() == "object" and member(value, src, "__nvimCursor") then
        local list = member(value, src, "documents")
        docs, more = elements(list), text(member(value, src, "more"), src) == "true"
        json = text(list, src)
    elseif value:type() == "array" then
        local all = elements(value)
        local objects = #all > 0
            and vim.iter(all):all(function(e)
                return e:type() == "object" and not ejson(e, src)
            end)
        docs = objects and all or nil
    end

    if is_error(value, src) then
        local lines = vim.split(decode(member(value, src, "message"), src), "\n")
        add(
            st,
            0,
            { { decode(member(value, src, "name"), src) .. ": " .. lines[1], "DiagnosticError" } }
        )
        for i = 2, #lines do
            add(st, 0, { { lines[i], "DiagnosticError" } })
        end
        render_fields(st, 2, value, src, { name = true, message = true, stack = true })
    elseif docs then
        local count = #docs == 0 and "No documents"
            or ("%d document%s"):format(#docs, #docs == 1 and "" or "s")
                .. (more and ", more available" or "")
        add(st, 0, { { count, "Comment" } })
        render_documents(st, docs, src)
        if more then
            add(st, 0, {})
            add(st, 0, {
                {
                    ("Showing the first %d. Add .toArray() for all, or .skip(%d) for the next page."):format(
                        #docs,
                        #docs
                    ),
                    "Comment",
                },
            })
        end
        foldlevel = 1
    elseif value:type() == "object" and not ejson(value, src) then
        render_fields(st, 0, value, src)
    else
        render_value(st, 0, nil, value, src)
        foldlevel = 1
    end

    if from_file then
        vim.b[buf].dbmongo_json = json
    end
    vim.b[buf].dbmongo_view = json
    vim.b[buf].dbmongo_filter = filter

    -- dadbod marks results readonly; lift it while redrawing to avoid W10.
    vim.bo[buf].readonly, vim.bo[buf].modifiable = false, true
    vim.api.nvim_buf_set_lines(buf, 0, -1, false, st.lines)
    vim.bo[buf].readonly, vim.bo[buf].modifiable, vim.bo[buf].modified = true, false, false
    vim.api.nvim_buf_clear_namespace(buf, ns, 0, -1)
    for _, h in ipairs(st.hls) do
        vim.api.nvim_buf_set_extmark(buf, ns, h[1], h[2], { end_col = h[3], hl_group = h[4] })
    end

    for _, win in ipairs(vim.fn.win_findbuf(buf)) do
        vim.api.nvim_win_call(win, function()
            vim.wo.foldmethod = "manual"
            vim.wo.foldtext = "" -- a closed fold shows its first line, highlighted
            vim.wo.foldcolumn = "1"
            vim.opt_local.fillchars:append({
                fold = " ",
                foldopen = "▾",
                foldclose = "▸",
                foldsep = " ",
            })
            vim.cmd("normal! zE")
            for _, f in ipairs(st.folds) do
                vim.cmd(("%d,%dfold"):format(f[1], f[2]))
            end
            vim.wo.foldenable = true
            vim.wo.foldlevel = foldlevel
        end)
    end
end

--- Filter the result with jq; every filter runs on the original result.
---@param buf integer
function M.jq(buf)
    local json = vim.b[buf].dbmongo_json
    if not json then
        return vim.notify("No JSON result in this buffer", vim.log.levels.WARN)
    end
    vim.ui.input(
        { prompt = "jq filter (empty to reset): ", default = vim.b[buf].dbmongo_filter or "" },
        function(filter)
            if filter == nil then
                return
            elseif vim.trim(filter) == "" then
                return M.render(buf, json)
            end
            -- Collect every output so `.[] | .name` renders as one list.
            vim.system({ "jq", "[" .. filter .. "]" }, { stdin = json, text = true }, function(res)
                vim.schedule(function()
                    if res.code ~= 0 then
                        return vim.notify(
                            vim.trim(res.stderr),
                            vim.log.levels.ERROR,
                            { title = "jq" }
                        )
                    end
                    local src = res.stdout
                    if #vim.json.decode(src) == 1 then
                        src = vim.system({ "jq", ".[0]" }, { stdin = res.stdout, text = true })
                            :wait().stdout
                    end
                    M.render(buf, src, filter)
                end)
            end)
        end
    )
end

-- Completion in query buffers -------------------------------------------------
--
-- The query folder is a small JavaScript project typed by types/mongosh.d.ts.
-- collections.d.ts adds the connection's collections and, for collections a
-- query mentions, field names sampled from their documents in the background.

local TYPES = vim.fs.joinpath(vim.fn.stdpath("config"), "types", "mongosh.d.ts")
local SAMPLE_SIZE = 50
local FIELDS_TTL = 24 * 60 * 60 -- resample cached fields after a day

-- Collects field paths and their BSON kinds: [["config.tls", ["boolean"]], …].
-- Array elements are "path[]". Read-only: one $sample, at most 5 seconds.
local SAMPLE_SCRIPT = [[
const MAX_DEPTH = 5, MAX_PATHS = 400, seen = new Map();
function kind(v) {
  if (v === null || v === undefined) return "null";
  if (Array.isArray(v)) return "array";
  if (v instanceof Date) return "Date";
  const b = v._bsontype;
  if (b === "ObjectId" || b === "ObjectID") return "ObjectId";
  if (b === "Long" || b === "Int32" || b === "Double" || b === "Decimal128") return "number";
  if (b) return "any";
  const t = typeof v;
  return t === "string" || t === "number" || t === "boolean" ? t : t === "object" ? "object" : "any";
}
function walk(v, path, depth) {
  const k = kind(v);
  if (path) {
    if (!seen.has(path)) {
      if (seen.size >= MAX_PATHS) return;
      seen.set(path, new Set());
    }
    seen.get(path).add(k);
  }
  if (depth >= MAX_DEPTH) return;
  if (k === "object") for (const key of Object.keys(v)) walk(v[key], path ? path + "." + key : key, depth + 1);
  else if (k === "array") for (const e of v.slice(0, 50)) walk(e, path + "[]", depth + 1);
}
db.getCollection(%s).aggregate([{ $sample: { size: %d } }], { maxTimeMS: 5000 }).toArray().forEach((d) => walk(d, "", 0));
Array.from(seen, ([p, s]) => [p, Array.from(s)])]]

local state = {
    dir = nil, ---@type string? query folder
    known = {}, ---@type table<string, string[]> collections per connection, sidebar order
    fields = {}, ---@type table<string, table<string, { fetched: integer, paths: [string, string[]][] }>>
    inflight = {}, ---@type table<string, true>
    failed = {}, ---@type table<string, true> not retried until :MongoFields
}

local function write_if_changed(path, lines)
    if vim.fn.filereadable(path) == 0 or not vim.deep_equal(vim.fn.readfile(path), lines) then
        vim.fn.writefile(lines, path)
    end
end

--- Make the query folder a small JavaScript project, so the TypeScript server
--- roots there (it looks for a lockfile) and loads types/mongosh.d.ts.
---@param dir string
function M.setup_project(dir)
    state.dir = dir
    vim.fn.mkdir(dir, "p")
    write_if_changed(
        dir .. "/package-lock.json",
        { '{ "lockfileVersion": 3, "requires": true, "packages": {} }' }
    )
    write_if_changed(dir .. "/jsconfig.json", {
        vim.json.encode({
            compilerOptions = { lib = { "es2022" }, types = {}, checkJs = false },
            include = { "*.js", "*.d.ts" },
            files = { TYPES },
        }),
    })
    write_if_changed(
        dir .. "/_warmup.js",
        { "// Opened hidden to start the TypeScript server early (lua/dbmongo.lua)." }
    )
end

--- Start the TypeScript server for the query folder before the first query
--- buffer opens, by loading a placeholder file in a hidden buffer.
function M.warmup()
    local path = state.dir and state.dir .. "/_warmup.js"
    if not path or vim.fn.bufexists(path) == 1 then
        return
    end
    local buf = vim.fn.bufadd(path)
    vim.bo[buf].buflisted, vim.bo[buf].swapfile, vim.bo[buf].bufhidden = false, false, "hide"
    vim.fn.bufload(buf)
    vim.bo[buf].modifiable = false
end

-- Database methods; a collection with one of these names would clash.
local function database_members()
    local members, inside = {}, false
    for _, line in ipairs(vim.fn.readfile(TYPES)) do
        if line:match("^interface Database ") then
            inside = true
        elseif inside and line:match("^}") then
            break
        elseif inside then
            local name = line:match("^%s+([%w_]+)[<(]")
            if name then
                members[name] = true
            end
        end
    end
    return members
end

local function cache_file(db_key)
    return vim.fs.joinpath(
        vim.fn.stdpath("cache"),
        "dbmongo",
        db_key:gsub("[^%w_.-]", "_") .. ".json"
    )
end

local function cached_fields(db_key)
    if not state.fields[db_key] then
        local ok, data = pcall(function()
            return vim.json.decode(table.concat(vim.fn.readfile(cache_file(db_key)), "\n"))
        end)
        state.fields[db_key] = ok and type(data) == "table" and data or {}
    end
    return state.fields[db_key]
end

local function new_node()
    return { kinds = {}, order = {}, children = {} }
end

local TS_KIND = {
    string = "string",
    number = "number",
    boolean = "boolean",
    Date = "Date",
    ObjectId = "ObjectId",
    null = "null",
}

local function ts_type(node)
    local parts, seen = {}, {}
    local function add(t)
        if not seen[t] then
            seen[t], parts[#parts + 1] = true, t
        end
    end
    for _, k in ipairs(node.kinds) do
        if k == "object" then
            if #node.order == 0 then
                add("Document")
            else
                local members = {}
                for _, key in ipairs(node.order) do
                    members[#members + 1] = ("%s?: %s"):format(
                        vim.json.encode(key),
                        ts_type(node.children[key])
                    )
                end
                add("{ " .. table.concat(members, "; ") .. " }")
            end
        elseif k == "array" then
            add(node.elem and ("(%s)[]"):format(ts_type(node.elem)) or "any[]")
        else
            add(TS_KIND[k] or "any")
        end
    end
    return #parts > 0 and table.concat(parts, " | ") or "any"
end

--- Document type, field path union and filter type for sampled paths.
local function field_types(paths)
    local root, nodes = new_node(), {}
    for _, entry in ipairs(paths) do
        local node = root
        for segment in entry[1]:gmatch("[^.]+") do
            local name, arrays = segment:match("^(.-)([%[%]]*)$")
            if not node.children[name] then
                node.children[name] = new_node()
                node.order[#node.order + 1] = name
            end
            node = node.children[name]
            for _ = 1, #arrays / 2 do
                node.elem = node.elem or new_node()
                node = node.elem
            end
        end
        vim.list_extend(node.kinds, entry[2])
        nodes[#nodes + 1] = { entry[1], node }
    end
    root.kinds = { "object" }

    local flat, filter, seen = {}, {}, {}
    for _, item in ipairs(nodes) do
        local path = item[1]:gsub("%[%]", "")
        if not seen[path] then
            seen[path] = true
            flat[#flat + 1] = vim.json.encode(path)
            filter[#filter + 1] = ("%s?: Cond<%s>"):format(vim.json.encode(path), ts_type(item[2]))
        end
    end
    return ts_type(root),
        #flat > 0 and table.concat(flat, " | ") or "string",
        "{ " .. table.concat(filter, "; ") .. " }"
end

--- Write collections.d.ts: the connection's collections, with document, path
--- and filter types for those whose fields have been sampled.
---@param db_key string b:dbui_db_key_name
function M.write_collections(db_key)
    local collections = state.known[db_key]
    if not state.dir or not collections then
        return
    end
    local reserved, cache = database_members(), cached_fields(db_key)
    local lines = {
        "// Generated by lua/dbmongo.lua from the dadbod-ui sidebar and sampled documents.",
        "interface Database {",
    }
    local types = {}
    for i, name in ipairs(collections) do
        if not reserved[name] then
            local entry = cache[name]
            if entry then
                local id = name:gsub("[^%w_]", "_") .. "_" .. i
                lines[#lines + 1] = ("    /** Fields from %d sampled documents, %s. :MongoFields to refresh. */"):format(
                    SAMPLE_SIZE,
                    os.date("%Y-%m-%d %H:%M", entry.fetched)
                )
                lines[#lines + 1] = ("    %s: Collection<MongoDoc_%s, MongoFilter_%s, MongoPath_%s>;"):format(
                    vim.json.encode(name),
                    id,
                    id,
                    id
                )
                local doc, paths, filter = field_types(entry.paths)
                vim.list_extend(types, {
                    ("type MongoDoc_%s = %s;"):format(id, doc),
                    ("type MongoPath_%s = %s;"):format(id, paths),
                    ("type MongoFilter_%s = Filter & %s;"):format(id, filter),
                })
            else
                lines[#lines + 1] = ("    %s: Collection;"):format(vim.json.encode(name))
            end
        end
    end
    lines[#lines + 1] = "}"
    write_if_changed(state.dir .. "/collections.d.ts", vim.list_extend(lines, types))
end

--- Sample a collection's documents in the background and cache its fields.
local function fetch_fields(db_key, name)
    local id = db_key .. "\0" .. name
    if state.inflight[id] then
        return
    end
    local info = vim.fn["db_ui#get_conn_info"](db_key)
    if not info.connected then
        return
    end
    state.inflight[id] = true
    local cmd = vim.fn["db#adapter#mongodb#interactive"](info.conn)
    vim.list_extend(cmd, {
        "--quiet",
        "--json=relaxed",
        "--eval",
        SAMPLE_SCRIPT:format(vim.json.encode(name), SAMPLE_SIZE),
    })
    vim.system(cmd, { text = true, timeout = 30000 }, function(res)
        vim.schedule(function()
            state.inflight[id] = nil
            local ok, paths = pcall(vim.json.decode, res.stdout or "")
            if res.code ~= 0 or not ok or not vim.islist(paths) then
                state.failed[id] = true
                local why = ok and type(paths) == "table" and paths.message
                    or vim.trim(res.stderr or "")
                return vim.notify(
                    ("Couldn't sample fields of %s: %s"):format(name, why),
                    vim.log.levels.WARN
                )
            end
            state.failed[id] = nil
            local cache = cached_fields(db_key)
            cache[name] = { fetched = os.time(), paths = paths }
            vim.fn.mkdir(vim.fs.dirname(cache_file(db_key)), "p")
            vim.fn.writefile({ vim.json.encode(cache) }, cache_file(db_key))
            M.write_collections(db_key)
            vim.notify(("Loaded %d fields of %s"):format(#paths, name))
        end)
    end)
end

--- Collections a query buffer mentions: the one it was opened for, db.name,
--- db["name"] and getCollection("name"), limited to the sidebar's list.
local function mentioned(buf, db_key)
    local known = {}
    for _, name in ipairs(state.known[db_key] or {}) do
        known[name] = true
    end
    local found, out = {}, {}
    local function add(name)
        if name and known[name] and not found[name] then
            found[name], out[#out + 1] = true, name
        end
    end
    add((vim.b[buf].dbui_table_name or ""):gsub("^db%.", ""))
    local text = table.concat(vim.api.nvim_buf_get_lines(buf, 0, -1, false), "\n")
    for name in text:gmatch("db%.([%a_$][%w_$]*)") do
        add(name)
    end
    for name in text:gmatch("db%[%s*[\"']([^\"']+)[\"']%s*%]") do
        add(name)
    end
    for name in text:gmatch("getCollection%(%s*[\"']([^\"']+)[\"']") do
        add(name)
    end
    return out
end

local function load_fields(buf, db_key, force)
    local cache = cached_fields(db_key)
    for _, name in ipairs(mentioned(buf, db_key)) do
        local entry = cache[name]
        local stale = not entry or os.time() - entry.fetched > FIELDS_TTL
        if force or (stale and not state.failed[db_key .. "\0" .. name]) then
            fetch_fields(db_key, name)
        end
    end
end

--- Set up completion for a MongoDB query buffer: write the collection types and
--- sample fields of the collections it mentions, now and as you type.
---@param buf integer
---@param db_key string b:dbui_db_key_name
function M.attach(buf, db_key)
    local info = vim.fn["db_ui#get_conn_info"](db_key)
    if not (info.scheme or ""):match("^mongodb") then
        return
    end
    state.known[db_key] = vim.tbl_map(function(t)
        return (t:gsub("^db%.", ""))
    end, info.tables or {})
    M.write_collections(db_key)
    load_fields(buf, db_key)

    local group = vim.api.nvim_create_augroup("dbmongo_fields_" .. buf, { clear = true })
    local timer = assert(vim.uv.new_timer())
    vim.api.nvim_create_autocmd({ "TextChanged", "TextChangedI", "BufEnter" }, {
        group = group,
        buffer = buf,
        desc = "Sample fields of collections the query mentions",
        callback = function()
            timer:stop()
            timer:start(
                500,
                0,
                vim.schedule_wrap(function()
                    if vim.api.nvim_buf_is_valid(buf) then
                        load_fields(buf, db_key)
                    end
                end)
            )
        end,
    })
    vim.api.nvim_create_autocmd("BufWipeout", {
        group = group,
        buffer = buf,
        callback = function()
            timer:close()
        end,
    })
end

--- :MongoFields [collection…] resamples fields now; without arguments, of the
--- collections the current query mentions.
---@param names string[]
function M.refresh(names)
    local buf = vim.api.nvim_get_current_buf()
    local db_key = vim.b[buf].dbui_db_key_name
    if not db_key or not state.known[db_key] then
        return vim.notify("Run :MongoFields from a MongoDB query buffer", vim.log.levels.WARN)
    end
    if #names == 0 then
        return load_fields(buf, db_key, true)
    end
    for _, name in ipairs(names) do
        if vim.tbl_contains(state.known[db_key], name) then
            fetch_fields(db_key, name)
        else
            vim.notify(("No collection %s in the sidebar"):format(name), vim.log.levels.WARN)
        end
    end
end

--- Collection names for :MongoFields completion.
---@param arglead string
function M.complete_collections(arglead)
    return vim.tbl_filter(function(name)
        return vim.startswith(name, arglead)
    end, state.known[vim.b.dbui_db_key_name or ""] or {})
end

--- Copy the JSON on screen (jq output if filtered) to the register.
---@param buf integer
function M.yank(buf)
    local json = vim.b[buf].dbmongo_view
    if not json then
        return vim.notify("No JSON result in this buffer", vim.log.levels.WARN)
    end
    vim.fn.setreg(vim.v.register, json)
    vim.notify("Copied result JSON")
end

return M
