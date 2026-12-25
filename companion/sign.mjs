// GitHub Actions only. Preserve the 1.x Ed25519 message and raw signature format.
import { createHash, createPrivateKey, sign } from 'node:crypto'
import { readFileSync, writeFileSync } from 'node:fs'

const [, , version, path] = process.argv
const seed = Buffer.from(process.env.COMPANION_SIGNING_SEED ?? '', 'base64')
if (seed.length !== 32) throw new Error('Missing or invalid signing seed')

// RFC 8410 PKCS#8 Ed25519 private key containing the existing 32-byte seed.
const key = createPrivateKey({
  format: 'der',
  type: 'pkcs8',
  key: Buffer.concat([Buffer.from('302e020100300506032b657004220420', 'hex'), seed])
})
const digest = createHash('sha256').update(readFileSync(path)).digest('hex')
const message = Buffer.from(`CraftCooldownAlert windows-amd64 ${version}\n${digest}`)
writeFileSync(path + '.sig', sign(null, message, key), { flag: 'wx' })
