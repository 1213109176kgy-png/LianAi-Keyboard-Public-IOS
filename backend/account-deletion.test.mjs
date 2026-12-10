import test from 'node:test'
import assert from 'node:assert/strict'
import { installAccountDeletion } from './account-deletion.mjs'

function fixture({ saveFails = false, limited = false } = {}) {
  const user = { id: 'delete-me', phone: '13900000001', salt: 'salt', passwordHash: 'salt: pass word ', tokens: [{ token: 'one' }, { token: 'two' }], appKeys: ['lianai', 'other'] }
  const other = { id: 'keep-me', phone: '13900000002', tokens: [{ token: 'other' }] }
  const db = {
    appUsers: [user, other], subscriptions: [{ userId: user.id }, { userId: other.id }],
    aiUsage: [{ userId: user.id, userPhone: user.phone }, { userId: '', userPhone: user.phone }, { userId: other.id, userPhone: other.phone }],
    activity: [{ u: user.id }, { u: other.id }],
    orders: [{ id: 'paid', userId: user.id, amountFen: 100, status: 'paid' }],
    payment: { enabled: true }
  }
  let handlers, saves = 0
  const requireAppUser = (req, res, next) => {
    if (!req.appUser) { res.statusCode = 401; return }
    return next()
  }
  installAccountDeletion({ post(path, ...chain) { assert.equal(path, '/api/app/auth/delete-account'); handlers = chain } }, {
    db, requireAppUser, wrap: fn => fn, hashWithSalt: (p, s) => `${s}:${p}`,
    authRateLimited: () => limited, save: () => { saves++; if (saveFails) throw Error('private path') }
  })
  const invoke = async (body = { password: ' pass word ', confirmation: 'DELETE' }, account = user) => {
    const req = { body, appUser: account }
    const res = { statusCode: 200, set() {}, json(value) { this.body = value } }
    await handlers[0](req, res, () => handlers[1](req, res))
    return res
  }
  return { db, user, other, invoke, saves: () => saves }
}

test('requires authentication; invalid password and absent confirmation cannot delete', async () => {
  const f = fixture()
  assert.equal((await f.invoke({}, null)).statusCode, 401)
  for (const body of [{ password: 'wrong', confirmation: 'DELETE' }, { password: ' pass word ' }, { password: 123, confirmation: 'DELETE' }]) {
    await assert.rejects(() => f.invoke(body), e => e.status === 400)
  }
  assert.equal(f.db.appUsers.length, 2)
  assert.equal(f.saves(), 0)
})
test('permanent deletion removes all sessions and linked records, preserves other users and payment', async () => {
  const f = fixture()
  const orders = structuredClone(f.db.orders)
  const payment = structuredClone(f.db.payment)
  assert.deepEqual((await f.invoke()).body, { ok: true, deleted: true })
  assert.deepEqual(f.db.appUsers, [f.other])
  assert.equal(f.db.appUsers.some(u => u.tokens.some(t => ['one', 'two'].includes(t.token))), false)
  assert.deepEqual(f.db.subscriptions, [{ userId: f.other.id }])
  assert.deepEqual(f.db.activity, [{ u: f.other.id }])
  assert.deepEqual(f.db.aiUsage, [{ userId: f.other.id, userPhone: f.other.phone }])
  assert.deepEqual(f.db.orders, orders)
  assert.deepEqual(f.db.payment, payment)
  assert.equal(f.saves(), 1)
  await assert.rejects(() => f.invoke(), e => e.status === 401)
})
test('save failure rolls back account and linked data without returning success', async () => {
  const f = fixture({ saveFails: true })
  const before = structuredClone(f.db)
  await assert.rejects(() => f.invoke(), e => e.status === 503 && !e.message.includes('private'))
  assert.deepEqual(f.db, before)
})
test('rate-limited attempts never delete data', async () => {
  const f = fixture({ limited: true })
  await assert.rejects(() => f.invoke(), e => e.status === 429)
  assert.equal(f.db.appUsers.length, 2)
  assert.equal(f.saves(), 0)
})
