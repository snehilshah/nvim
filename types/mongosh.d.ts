// Types for mongosh query buffers (vim-dadbod-ui), so the TypeScript server can
// complete the shell API. Hand-written: @mongosh/shell-api types every call as a
// Promise and declares no `db`. Collection names and sampled field names come
// from a generated collections.d.ts next to the queries (see lua/dbmongo.lua).
//
// Generics: T is a collection's document type, F its filter type and P the
// union of its field paths ("name" | "config.tls" | …); all default to "any".

type Document = { [key: string]: any };
/** A field path, or any other string. */
type Path<P extends string> = P | (string & {});
/** An object keyed by field path. */
type Fields<P extends string, V> = { [K in P]?: V } & { [field: string]: V };
/** A field's value or a condition on it. */
type Cond<V> = V | FieldOperators | RegExp | null;

interface FieldOperators {
    /** Matches values equal to the given value. */
    $eq?: any;
    /** Matches values not equal to the given value. */
    $ne?: any;
    $gt?: any;
    $gte?: any;
    $lt?: any;
    $lte?: any;
    /** Matches any of the values in the array. */
    $in?: any[];
    /** Matches none of the values in the array. */
    $nin?: any[];
    /** true: the field exists (even if null). */
    $exists?: boolean;
    /** BSON type name ("string", "objectId", …) or number. */
    $type?: string | number | (string | number)[];
    $regex?: string | RegExp;
    /** Regex flags for $regex, e.g. "i". */
    $options?: string;
    /** An array element matches all these conditions. */
    $elemMatch?: Filter;
    $size?: number;
    $all?: any[];
    $not?: FieldOperators | RegExp;
    $mod?: [number, number];
}

interface Filter {
    $and?: Filter[];
    $or?: Filter[];
    $nor?: Filter[];
    /** Use aggregation expressions, e.g. { $expr: { $gt: ["$a", "$b"] } }. */
    $expr?: any;
    $text?: { $search: string; $language?: string; $caseSensitive?: boolean };
    $where?: string | Function;
    $comment?: string;
    [field: string]: FieldOperators | string | number | boolean | null | Date | RegExp | Document | any[];
}

interface UpdateOperators<P extends string = string> {
    $set?: Fields<P, any>;
    $unset?: Fields<P, any>;
    $inc?: Fields<P, number>;
    $mul?: Fields<P, number>;
    $min?: Fields<P, any>;
    $max?: Fields<P, any>;
    $rename?: Fields<P, string>;
    $setOnInsert?: Fields<P, any>;
    $currentDate?: Fields<P, true | { $type: "date" | "timestamp" }>;
    $push?: Fields<P, any>;
    $addToSet?: Fields<P, any>;
    $pull?: Fields<P, any>;
    $pullAll?: Fields<P, any[]>;
    $pop?: Fields<P, 1 | -1>;
}
type Update<P extends string = string> = UpdateOperators<P> | Stage[];

type Sort<P extends string = string> = Fields<P, 1 | -1 | { $meta: "textScore" }>;
type Projection<P extends string = string> = Fields<P, any>;

interface Accumulators {
    $sum?: any;
    $avg?: any;
    $min?: any;
    $max?: any;
    $first?: any;
    $last?: any;
    $push?: any;
    $addToSet?: any;
    $count?: {};
    $top?: Document;
    $bottom?: Document;
}

interface Stage<F = Filter, P extends string = string> {
    /** Keep documents matching the filter. Put it first to use indexes. */
    $match?: F;
    /** Group by _id and compute accumulators: { _id: "$field", n: { $sum: 1 } }. */
    $group?: { _id: any; [field: string]: Accumulators | any };
    $project?: Projection<P>;
    $addFields?: Document;
    $set?: Document;
    $unset?: Path<P> | Path<P>[];
    $sort?: Sort<P>;
    $limit?: number;
    $skip?: number;
    /** One document per array element: "$tags". */
    $unwind?: `$${P}` | (string & {}) | { path: `$${P}` | (string & {}); includeArrayIndex?: string; preserveNullAndEmptyArrays?: boolean };
    /** Join another collection. */
    $lookup?: {
        from: string;
        localField?: Path<P>;
        foreignField?: string;
        as: string;
        let?: Document;
        pipeline?: Stage[];
    };
    $count?: string;
    $facet?: { [output: string]: Stage<F, P>[] };
    $replaceRoot?: { newRoot: any };
    $replaceWith?: any;
    $sample?: { size: number };
    $sortByCount?: any;
    $bucket?: Document;
    $bucketAuto?: Document;
    $graphLookup?: Document;
    $unionWith?: string | { coll: string; pipeline?: Stage[] };
    $setWindowFields?: Document;
    $densify?: Document;
    $fill?: Document;
    $geoNear?: Document;
    $redact?: any;
    $out?: string | { db: string; coll: string };
    $merge?: string | Document;
}

type Verbosity = "queryPlanner" | "executionStats" | "allPlansExecution";

interface Cursor<T = Document, P extends string = string> {
    /** Return at most n documents. */
    limit(n: number): Cursor<T, P>;
    /** Skip the first n documents. */
    skip(n: number): Cursor<T, P>;
    /** 1 ascending, -1 descending: { createdAt: -1 }. */
    sort(spec: Sort<P>): Cursor<T, P>;
    /** Fields to return: { name: 1, _id: 0 }. */
    project(spec: Projection<P>): Cursor<T, P>;
    projection(spec: Projection<P>): Cursor<T, P>;
    batchSize(n: number): Cursor<T, P>;
    hint(index: string | Fields<P, 1 | -1>): Cursor<T, P>;
    collation(spec: Document): Cursor<T, P>;
    comment(text: string): Cursor<T, P>;
    maxTimeMS(ms: number): Cursor<T, P>;
    allowDiskUse(allow?: boolean): Cursor<T, P>;
    readPref(mode: string): Cursor<T, P>;
    noCursorTimeout(): Cursor<T, P>;
    min(spec: Fields<P, any>): Cursor<T, P>;
    max(spec: Fields<P, any>): Cursor<T, P>;
    returnKey(enabled: boolean): Cursor<T, P>;
    showRecordId(): Cursor<T, P>;
    /** All remaining documents (no 20-document page). */
    toArray(): T[];
    forEach(fn: (doc: T) => void): void;
    map<U>(fn: (doc: T) => U): Cursor<U>;
    hasNext(): boolean;
    next(): T | null;
    tryNext(): T | null;
    /** Count by iterating the cursor. */
    itcount(): number;
    size(): number;
    explain(verbosity?: Verbosity): Document;
    pretty(): Cursor<T, P>;
    isExhausted(): boolean;
    close(): void;
}

interface AggregationCursor<T = Document> {
    /** All results (no 20-document page). */
    toArray(): T[];
    forEach(fn: (doc: T) => void): void;
    map<U>(fn: (doc: T) => U): AggregationCursor<U>;
    hasNext(): boolean;
    next(): T | null;
    tryNext(): T | null;
    itcount(): number;
    batchSize(n: number): AggregationCursor<T>;
    maxTimeMS(ms: number): AggregationCursor<T>;
    explain(verbosity?: Verbosity): Document;
    pretty(): AggregationCursor<T>;
    isExhausted(): boolean;
    close(): void;
}

interface WriteResult {
    acknowledged: boolean;
    insertedId?: any;
    insertedIds?: { [index: number]: any };
    matchedCount?: number;
    modifiedCount?: number;
    upsertedCount?: number;
    upsertedId?: any;
    deletedCount?: number;
}

interface Collection<T = Document, F = Filter, P extends string = string> {
    /** Documents matching the filter; shows the first 20 (see .toArray()). */
    find(filter?: F, projection?: Projection<P>, options?: Document): Cursor<T, P>;
    /** The first matching document, or null. */
    findOne(filter?: F, projection?: Projection<P>, options?: Document): T | null;
    /** Run an aggregation pipeline. */
    aggregate(pipeline: Stage<F, P>[], options?: Document): AggregationCursor;
    aggregate(...stages: Stage<F, P>[]): AggregationCursor;
    /** Exact count of matching documents. */
    countDocuments(filter?: F, options?: Document): number;
    /** Fast count from collection metadata (no filter). */
    estimatedDocumentCount(options?: Document): number;
    /** Distinct values of a field: distinct("status", { active: true }). */
    distinct(field: Path<P>, filter?: F, options?: Document): any[];
    insertOne(doc: Partial<T> | Document, options?: Document): WriteResult;
    insertMany(docs: (Partial<T> | Document)[], options?: Document): WriteResult;
    updateOne(filter: F, update: Update<P>, options?: { upsert?: boolean; arrayFilters?: Document[]; [key: string]: any }): WriteResult;
    updateMany(filter: F, update: Update<P>, options?: { upsert?: boolean; arrayFilters?: Document[]; [key: string]: any }): WriteResult;
    replaceOne(filter: F, replacement: Partial<T> | Document, options?: { upsert?: boolean; [key: string]: any }): WriteResult;
    deleteOne(filter: F, options?: Document): WriteResult;
    deleteMany(filter: F, options?: Document): WriteResult;
    findOneAndUpdate(filter: F, update: Update<P>, options?: { returnDocument?: "before" | "after"; upsert?: boolean; projection?: Projection<P>; sort?: Sort<P>; [key: string]: any }): T | null;
    findOneAndReplace(filter: F, replacement: Partial<T> | Document, options?: { returnDocument?: "before" | "after"; upsert?: boolean; [key: string]: any }): T | null;
    findOneAndDelete(filter: F, options?: { projection?: Projection<P>; sort?: Sort<P>; [key: string]: any }): T | null;
    bulkWrite(operations: Document[], options?: Document): Document;
    createIndex(keys: Fields<P, 1 | -1 | "text" | "2dsphere" | "hashed">, options?: { unique?: boolean; name?: string; sparse?: boolean; expireAfterSeconds?: number; partialFilterExpression?: F; [key: string]: any }): string;
    createIndexes(specs: Document[], options?: Document): string[];
    getIndexes(): Document[];
    dropIndex(index: string | Document): Document;
    drop(): boolean;
    renameCollection(newName: string, dropTarget?: boolean): Document;
    stats(options?: Document): Document;
    explain(verbosity?: Verbosity): Collection<T, F, P>;
    getName(): string;
    getFullName(): string;
    getDB(): Database;
}

interface Database {
    /** Collection by name, for names that aren't valid identifiers. */
    getCollection<T = Document>(name: string): Collection<T>;
    getCollectionNames(filter?: Document): string[];
    getCollectionInfos(filter?: Document, options?: Document): Document[];
    getName(): string;
    /** Another database on the same connection, like `use` in a script. */
    getSiblingDB(name: string): Database;
    createCollection(name: string, options?: Document): Document;
    createView(name: string, source: string, pipeline: Stage[], options?: Document): Document;
    dropDatabase(): Document;
    /** Database-level aggregation, e.g. [{ $currentOp: {} }]. */
    aggregate(pipeline: Stage[] | Document[], options?: Document): AggregationCursor;
    runCommand(command: Document | string): Document;
    adminCommand(command: Document | string): Document;
    stats(scale?: number): Document;
    serverStatus(): Document;
    currentOp(filter?: Document): Document;
    killOp(opId: number): Document;
    version(): string;
    hello(): Document;
}

/** The current database. */
declare const db: Database;
declare const rs: any;
declare const sh: any;

interface ObjectId {
    toHexString(): string;
    getTimestamp(): Date;
    equals(other: ObjectId): boolean;
}
declare const ObjectId: { new (hex?: string): ObjectId; (hex?: string): ObjectId; createFromTime(seconds: number): ObjectId };
/** A Date; ISODate("2026-01-31T00:00:00Z"). */
declare function ISODate(iso?: string): Date;
declare function Long(value: number | string): number;
declare function NumberLong(value: number | string): number;
declare function NumberInt(value: number | string): number;
declare function Int32(value: number | string): number;
declare function Double(value: number | string): number;
declare function Decimal128(value: string): number;
declare function NumberDecimal(value: string): number;
declare function UUID(value?: string): any;
declare function Timestamp(spec?: { t: number; i: number }): any;
declare function BinData(subtype: number, base64: string): any;
declare function MinKey(): any;
declare function MaxKey(): any;
declare function print(...values: any[]): void;
declare function printjson(value: any): void;
declare function sleep(ms: number): void;
declare const EJSON: {
    stringify(value: any, replacer?: any, space?: number | string, options?: { relaxed?: boolean }): string;
    parse(text: string, options?: { relaxed?: boolean }): any;
};
