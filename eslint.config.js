// @ts-check
import babelParser from '@babel/eslint-parser';
import { createRule } from '@interlace/eslint-devkit';

const src = ['src/**/*.ts', 'src/**/*.tsx'];
const business = ['src/modules/**/*.ts', 'src/application.ts', 'src/scheduled.ts'];
const tsFiles = ['**/*.ts', '**/*.tsx'];
const tsxFiles = ['**/*.tsx'];

function reportPattern(context, pattern, messageId, data = {}) {
  const source = context.sourceCode.getText();
  for (const match of source.matchAll(pattern)) {
    context.report({ loc: context.sourceCode.getLocFromIndex(match.index), messageId, data: { ...data, line: String(source.slice(0, match.index).split('\n').length) } });
  }
}

const requireTenantScope = createRule({
  name: 'require-tenant-scope',
  meta: {
    type: 'problem',
    docs: { description: 'Require organization_id in raw SQL writes on tenant-owned tables.' },
    messages: {
      missingTenantScope:
        'SQL write for {{table}} on line {{line}} has no organization_id. AI fix: add organization_id=? to WHERE/VALUES and bind actor.orgId.',
    },
    schema: [],
  },
  defaultOptions: [],
  create(context) {
    const writePattern = /\b(INSERT\s+INTO|UPDATE|DELETE\s+FROM)\s+[`"]?(store|product|conversation|message|send_intent|send_attempt|knowledge_document|reply_policy|export_job|accounting_rule)[`"]?(?![a-z_])/gi;
    const source = context.sourceCode.getText();
    for (const match of source.matchAll(writePattern)) {
      const table = match[2];
      const statement = source.slice(match.index, match.index + 2000);
      if (!statement.includes('organization_id')) {
        const line = source.slice(0, match.index).split('\n').length;
        context.report({ loc: context.sourceCode.getLocFromIndex(match.index), messageId: 'missingTenantScope', data: { table, line: String(line) } });
      }
    }
    return {};
  },
});

const noRawBusinessFetch = createRule({
  name: 'no-raw-business-fetch',
  meta: {
    type: 'problem',
    docs: { description: 'Business modules must stay behind the pinned HTTP adapters.' },
    messages: {
      useAdapter:
        'Raw fetch on line {{line}} bypasses Ozon adapter validation. AI fix: use readOzonJSON/readOzonPDF or inject a fetcher at the boundary.',
    },
    schema: [],
  },
  defaultOptions: [],
  create(context) {
    if (context.filename.replaceAll('\\', '/').endsWith('/ozon/read.ts')) return {};
    reportPattern(context, /\bfetch\s*\(/g, 'useAdapter');
    return {};
  },
});

const requireBoundedJsonEach = createRule({
  name: 'require-bounded-json-each',
  meta: {
    type: 'problem',
    docs: { description: 'Bound JSON arrays before passing them to json_each SQL.' },
    messages: {
      boundJson:
        'json_each on line {{line}} has no visible length/page guard. AI fix: validate array length and JSON byte size before db.prepare/db.batch.',
    },
    schema: [],
  },
  defaultOptions: [],
  create(context) {
    const source = context.sourceCode.getText();
    if (!source.includes('json_each(')) return {};
    if (/length\(|byteLength|maximum|MAX_|\bLIMIT\b|> *\d+/.test(source)) return {};
    const line = source.slice(0, source.indexOf('json_each(')).split('\n').length;
    context.report({ loc: { line, column: 0 }, messageId: 'boundJson', data: { line: String(line) } });
    return {};
  },
});

const noConsoleLog = createRule({
  name: 'no-console-log',
  meta: {
    type: 'problem',
    docs: { description: 'Use structured logging instead of console.log in application code.' },
    messages: {
      useLogger: 'console.log on line {{line}} is not structured. AI fix: use logEvent(event, fields) from platform/log.',
    },
    schema: [],
  },
  defaultOptions: [],
  create(context) {
    reportPattern(context, /\bconsole\.log\s*\(/g, 'useLogger');
    return {};
  },
});

const noTsIgnore = createRule({
  name: 'no-ts-ignore',
  meta: {
    type: 'problem',
    docs: { description: 'Do not silence TypeScript errors in application code.' },
    messages: {
      noIgnore: '@ts-ignore on line {{line}} hides a type error. AI fix: correct the type or narrow the value explicitly.',
    },
    schema: [],
  },
  defaultOptions: [],
  create(context) {
    reportPattern(context, /@ts-ignore/g, 'noIgnore');
    return {};
  },
});

const noHardcodedSecret = createRule({
  name: 'no-hardcoded-secret',
  meta: {
    type: 'problem',
    docs: { description: 'Avoid literal secret values in application code.' },
    messages: {
      noLiteral:
        'Hard-coded secret-like literal on line {{line}}. AI fix: read from env/desktop secrets and validate at the boundary.',
    },
    schema: [],
  },
  defaultOptions: [],
  create(context) {
    reportPattern(context, /\b(password|apiKey|secret)\s*[:=]\s*['"][^'"]{8,}['"]/gi, 'noLiteral');
    return {};
  },
});

const dingbell = {
  meta: { name: 'dingbell', version: '1.0.0' },
  rules: {
    'require-tenant-scope': requireTenantScope,
    'no-raw-business-fetch': noRawBusinessFetch,
    'require-bounded-json-each': requireBoundedJsonEach,
    'no-console-log': noConsoleLog,
    'no-ts-ignore': noTsIgnore,
    'no-hardcoded-secret': noHardcodedSecret,
  },
};

const parserForTs = presets => ({
  parser: babelParser,
  parserOptions: { requireConfigFile: false, babelOptions: { presets } },
});

export default [
  {
    ignores: [
      '**/node_modules/**', '**/dist/**', '**/desktop-release/**', '**/.wrangler/**',
      '**/test-results/**', '**/third-party-licenses.json', 'docs/**', 'fixtures/**',
    ],
  },
  {
    files: tsFiles,
    languageOptions: parserForTs([['@babel/preset-typescript', { allExtensions: true, isTSX: false }]]),
    plugins: { dingbell },
    rules: {
      'dingbell/no-ts-ignore': 'error',
      'dingbell/no-console-log': 'error',
      'dingbell/no-hardcoded-secret': 'warn',
    },
  },
  {
    files: tsxFiles,
    languageOptions: parserForTs([
      ['@babel/preset-typescript', { allExtensions: true, isTSX: true }],
      ['@babel/preset-react', { runtime: 'automatic' }],
    ]),
  },
  {
    files: src,
    plugins: { dingbell },
    rules: {
      'dingbell/no-console-log': 'error',
      'dingbell/no-ts-ignore': 'error',
      'dingbell/no-hardcoded-secret': 'warn',
    },
  },
  {
    files: ['tests/**', 'src/**/*.test.ts', 'src/web/**/*.test.ts', 'probes/**'],
    plugins: { dingbell },
    rules: {
      'dingbell/no-console-log': 'off',
      'dingbell/no-hardcoded-secret': 'off',
    },
  },
  {
    files: ['src/platform/log.ts'],
    plugins: { dingbell },
    rules: { 'dingbell/no-console-log': 'off' },
  },
  {
    files: business,
    plugins: { dingbell },
    rules: {
      'dingbell/require-tenant-scope': 'error',
      'dingbell/no-raw-business-fetch': 'error',
      'dingbell/require-bounded-json-each': 'warn',
    },
  },
];
