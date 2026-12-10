// Companion endpoint for the existing first-party account service.
// Financial order records stay untouched; the deleted account (including its
// phone/password/tokens) no longer exists to associate them with a login.
export function installAccountDeletion(app, {
  db, save, requireAppUser, wrap, hashWithSalt, authRateLimited
}) {
  app.post('/api/app/auth/delete-account', requireAppUser, wrap(async (req, res) => {
    const fail = (message, status = 400) => Object.assign(new Error(message), { status })
    const user = req.appUser
    if (!user || !db.appUsers.includes(user)) throw fail('请先登录', 401)
    if (authRateLimited(`delete-account:${user.id}`)) throw fail('尝试次数过多，请 1 分钟后再试', 429)
    const { password, confirmation } = req.body || {}
    if (confirmation !== 'DELETE') throw fail('请确认永久注销账号')
    if (typeof password !== 'string' || !password.length || password.length > 64) {
      throw fail('请输入当前账号密码')
    }
    if (hashWithSalt(password, user.salt) !== user.passwordHash) throw fail('账号密码不正确')

    const keys = ['appUsers', 'subscriptions', 'aiUsage', 'activity']
    const previous = Object.fromEntries(keys.map(key => [key, db[key]]))
    db.appUsers = db.appUsers.filter(item => item.id !== user.id)
    db.subscriptions = (db.subscriptions || []).filter(item => item.userId !== user.id)
    db.aiUsage = (db.aiUsage || []).filter(item => item.userId !== user.id && item.userPhone !== user.phone)
    db.activity = (db.activity || []).filter(item => item.u !== user.id)
    try {
      save()
    } catch (error) {
      Object.assign(db, previous)
      // Do not leak filesystem details in an account response.
      throw fail('账号暂未注销，请稍后重试', 503)
    }
    res.set('Cache-Control', 'no-store')
    res.json({ ok: true, deleted: true })
  }))
}
