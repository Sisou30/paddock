/**
 * Refuses what should never reach a public repository: something that looks like a token or a key,
 * an address of somebody's home network, a personal e-mail address, a folder of somebody's computer,
 * or one of the files that hold a real home (paddock.yaml, *.local.*, .env).
 *
 *   pnpm check:private          → every tracked file
 *   pnpm check:private --self   → first proves that each rule still catches what it is for
 *
 * It runs in CI and before every push (.githooks/pre-push, see CONTRIBUTING.md).
 * It only knows shapes. A real entity id, a first name or a street look like any other word:
 * rule 1 of AGENTS.md still needs a pair of eyes. What it finds is never printed whole.
 * Exit code 1 when something must be removed.
 */
import { execFileSync } from 'node:child_process'
import { readFileSync } from 'node:fs'
import { join } from 'node:path'
import { fileURLToPath } from 'node:url'

const root = fileURLToPath(new URL('..', import.meta.url))

/** The only home-network addresses the documentation and the tests use. A new example reuses one of them. */
const EXAMPLE_ADDRESSES = ['192.168.1.0', '192.168.1.10', '192.168.1.20']
const EXAMPLE_HOSTS = ['homeassistant.local']
const PUBLIC_MAILBOXES = [/@users\.noreply\.github\.com$/i, /@example\.(com|org|net)$/i, /^git@github\.com$/i, /^root@homeassistant\.local$/i, /^noreply@/i]

interface Rule {
  name: string
  pattern: RegExp
  /** True for a match that is fine after all (a documented example, a file name that only looks like an address). */
  fine?: (match: string) => boolean
  advice: string
}

export const RULES: Rule[] = [
  {
    name: 'token',
    // what Home Assistant's long-lived tokens (and most web tokens) look like: three base64 parts
    pattern: /\beyJ[A-Za-z0-9_-]{12,}\.[A-Za-z0-9_-]{12,}\.[A-Za-z0-9_-]{6,}/g,
    advice: 'a token: revoke it in Home Assistant now, it has to be considered public',
  },
  {
    name: 'private key',
    pattern: /-----BEGIN [A-Z ]*PRIVATE KEY-----/g,
    advice: 'a private key: replace the key pair',
  },
  {
    name: 'service key',
    pattern: /\b(ghp_[A-Za-z0-9]{30,}|github_pat_[A-Za-z0-9_]{30,}|sk-[A-Za-z0-9_-]{30,}|AKIA[0-9A-Z]{16}|xox[abpr]-[A-Za-z0-9-]{10,})/g,
    advice: 'a key of an online service: revoke it there',
  },
  {
    name: 'secret value',
    // token = "…", api_key: …, password=… followed by a long value with digits in it (a name of the code has few)
    pattern: /\b[\w-]*(?:token|secret|password|passwd|api[_-]?key)[\w-]*["']?\s*[:=]\s*["']?[A-Za-z0-9_+/-]{24,}/gi,
    fine: (match) => (match.replace(/^.*[:=]\s*["']?/, '').match(/\d/g) ?? []).length < 4,
    advice: 'a value that looks like a secret: it belongs in secrets.yaml or in a *.local.* file',
  },
  {
    name: 'bare key',
    // 32 hexadecimal characters on their own: the shape of many API keys
    pattern: /(?<![0-9a-fA-F])[0-9a-f]{32}(?![0-9a-fA-F])/g,
    advice: 'a value that looks like an API key: it belongs in secrets.yaml',
  },
  {
    name: 'home network address',
    pattern: /\b(?:10\.\d{1,3}|192\.168|172\.(?:1[6-9]|2\d|3[01])|100\.(?:6[4-9]|[7-9]\d|1[01]\d|12[0-7]))\.\d{1,3}\.\d{1,3}\b/g,
    fine: (match) => EXAMPLE_ADDRESSES.includes(match),
    advice: `an address of a private network: use one of the examples (${EXAMPLE_ADDRESSES.join(', ')})`,
  },
  {
    name: 'local host name',
    pattern: /\bhttps?:\/\/[a-z0-9-]+\.local\b/gi,
    fine: (match) => EXAMPLE_HOSTS.some((host) => match.toLowerCase().endsWith('//' + host)),
    advice: 'the name of a machine at home: use homeassistant.local',
  },
  {
    name: 'e-mail address',
    pattern: /[A-Za-z0-9._+-]+@[A-Za-z0-9-]+(?:\.[A-Za-z0-9-]+)*\.[A-Za-z]{2,}/g,
    // icon@2x.png is a file, not a mailbox
    fine: (match) => PUBLIC_MAILBOXES.some((mailbox) => mailbox.test(match)) || /\.(png|jpe?g|svg|webp|gif|icns|ico)$/i.test(match),
    advice: 'an e-mail address: use name@example.com',
  },
  {
    name: 'Apple team',
    // a setting whose name ends in TEAM or TEAM_ID, followed by the ten characters that name an Apple Developer account
    pattern: /\b[A-Z_]*TEAM(?:_ID)?["']?\s*[:=,]\s*["']?[A-Z0-9]{10}\b/g,
    fine: (match) => /X{10}$/.test(match),
    advice: 'an Apple Developer team: it goes in apps/apple/Signing.local.xcconfig',
  },
  {
    name: 'folder of a computer',
    pattern: /(?:\/Users\/|\/home\/)[A-Za-z0-9._-]+\/|\b[A-Za-z]:\\Users\\[^\\\s]+\\/g,
    advice: "a folder of somebody's computer: write the path from the repository, or ~/…",
  },
]

/** Files that hold a real home or a credential: never tracked, whatever they contain. */
const PRIVATE_FILES = [/(^|\/)paddock\.yaml$/, /(^|\/)secrets\.yaml$/, /\.local\./, /\.(p8|pem|p12|key|mobileprovision)$/]
const privateFile = (path: string) => PRIVATE_FILES.some((p) => p.test(path)) || (/(^|\/)\.env(\.|$)/.test(path) && !path.endsWith('.env.example'))

/** Written by tools, full of hashes, never edited by hand. */
const GENERATED = [/(^|\/)pnpm-lock\.yaml$/, /(^|\/)Cargo\.lock$/]

export interface Finding {
  rule: string
  line: number
  excerpt: string
  advice: string
}

/** Enough to find it again, never enough to use it. */
const masked = (match: string) => (match.length <= 8 ? match.slice(0, 2) : match.slice(0, 6)) + '…'

export function scan(text: string): Finding[] {
  const found: Finding[] = []
  text.split('\n').forEach((content, index) => {
    for (const rule of RULES) {
      for (const [match] of content.matchAll(rule.pattern)) {
        if (!rule.fine?.(match)) found.push({ rule: rule.name, line: index + 1, excerpt: masked(match), advice: rule.advice })
      }
    }
  })
  return found
}

/** Each rule against what it is for, and against the examples it must leave alone. Samples are assembled here so this file passes its own check. */
function selfTest(): string[] {
  const j = (...parts: string[]) => parts.join('')
  const caught: Array<[string, string]> = [
    ['token', j('ey', 'JhbGciOiJIUzI1NiIsInR5', '.', 'eyJpc3MiOiJhYmMxMjM0NTY3', '.', 'c2lnbmF0dXJl')],
    ['private key', j('-----BEGIN OPENSSH ', 'PRIVATE KEY-----')],
    ['service key', j('gh', 'p_', 'a1B2c3D4e5F6g7H8i9J0k1L2m3N4o5P6')],
    ['secret value', j('HA_TOKEN', '=', 'k3J9xQ2mP8vL5nR7tY1wZ4bC6dF0')],
    ['secret value', j('api_key', ': "', 'A1b2C3d4E5f6G7h8I9j0K1l2', '"')],
    ['bare key', j('0123456789abcdef', '0123456789abcdef')],
    ['home network address', ['10', '0', '4', '17'].join('.')],
    ['home network address', ['192', '168', '86', '31'].join('.')],
    ['home network address', ['100', '101', '12', '7'].join('.')],
    ['local host name', j('http://', 'nas-garage', '.local', ':8096')],
    ['e-mail address', j('first.last', '@', 'mailbox.fr')],
    ['Apple team', j('DEVELOPMENT_', 'TEAM', ' = ', 'AB12CD34EF')],
    ['folder of a computer', j('/Us', 'ers/', 'somebody', '/Projects/')],
    ['folder of a computer', j('/ho', 'me/', 'somebody', '/paddock/')],
  ]
  const left: string[] = [
    ...EXAMPLE_ADDRESSES.map((a) => `http://${a}:8123`),
    'http://homeassistant.local:8123',
    'DEVELOPMENT_TEAM = XXXXXXXXXX',
    'DEVELOPMENT_TEAM =',
    'HA_HOST=root@homeassistant.local',
    'paduction@users.noreply.github.com',
    'icons/128x128@2x.png',
    'const token = localStorage.getItem(KEYS.token) || defaultCredentialsForThisDevice',
    "password: 'not-the-password'",
    'version 8.8.8.8 and 127.0.0.1 are not private',
    '/homeassistant/www/paddock.html',
  ]
  const problems: string[] = []
  for (const [rule, sample] of caught) if (!scan(sample).some((f) => f.rule === rule)) problems.push(`"${rule}" no longer catches its sample`)
  for (const sample of left) for (const f of scan(sample)) problems.push(`"${f.rule}" wrongly refuses: ${sample}`)
  for (const path of ['paddock.yaml', 'tools/deploy.local.env', 'server/plex-info/.env', 'keys/AuthKey.p8', 'apps/apple/Signing.local.xcconfig'])
    if (!privateFile(path)) problems.push(`${path} should be refused as a file`)
  for (const path of ['paddock.example.yaml', 'server/plex-info/.env.example', 'tools/deploy.example.env', 'apps/apple/Signing.example.xcconfig', 'apps/apple/Signing.xcconfig'])
    if (privateFile(path)) problems.push(`${path} should be accepted as a file`)
  return problems
}

function main() {
  if (process.argv.includes('--self')) {
    const problems = selfTest()
    if (problems.length) {
      console.error('check:private is broken:\n' + problems.map((p) => '  ' + p).join('\n'))
      process.exit(1)
    }
  }
  const tracked = execFileSync('git', ['ls-files', '-z'], { cwd: root, encoding: 'utf8' }).split('\0').filter(Boolean)
  const lines: string[] = []
  let read = 0
  for (const path of tracked) {
    if (privateFile(path)) {
      lines.push(`${path}  private file  this file holds a real home or a credential: git rm --cached it, it stays on the computer`)
      continue
    }
    if (GENERATED.some((g) => g.test(path))) continue
    let bytes: Buffer
    try {
      bytes = readFileSync(join(root, path))
    } catch {
      continue // deleted but not yet committed
    }
    if (bytes.subarray(0, 8000).includes(0)) continue // a picture, a font
    read++
    for (const f of scan(bytes.toString('utf8'))) lines.push(`${path}:${f.line}  ${f.rule}  ${f.excerpt}  → ${f.advice}`)
  }
  if (lines.length) {
    console.error(`check:private: ${lines.length} thing(s) that should not be public\n` + lines.map((l) => '  ' + l).join('\n'))
    console.error('\nA documented example wrongly refused? Add it to the examples at the top of tools/check-private.ts.')
    process.exit(1)
  }
  console.log(`check:private: nothing private in ${read} tracked files (shapes only: tokens, keys, home addresses, e-mails, folders)`)
}

main()
