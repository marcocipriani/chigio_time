'use strict';

const {
  contentForNotification,
  formatMinutes,
  isQuietTime,
  localDateId,
  routeForNotification,
  weekDateRange,
} = require('./notification_logic');

const SPAM_MAX_PER_DAY = 10;
const CLAIM_LEASE_MS = 5 * 60 * 1000;
const TERMINAL_PUSH_STATUSES = new Set([
  'sent',
  'suppressed',
  'no-token',
  'failed',
]);
const STALE_ERROR_CODES = new Set([
  'messaging/invalid-registration-token',
  'messaging/registration-token-not-registered',
]);
const TRANSIENT_ERROR_CODES = new Set([
  'messaging/internal-error',
  'messaging/server-unavailable',
  'messaging/unknown-error',
  'messaging/message-rate-exceeded',
  'messaging/quota-exceeded',
  'messaging/unavailable',
]);

function createNotificationRuntime({
  db,
  messaging,
  logger,
  nowDate,
  nowTimestamp,
  deleteField,
}) {
  async function onNotificationCreated(event) {
    const recipientUid = event.params.recipientUid;
    const notificationId = event.params.notifId;
    const notificationRef = db.doc(
      `users/${recipientUid}/notifications/${notificationId}`,
    );
    const profileRef = db.doc(`users/${recipientUid}`);
    const fcmRef = db.doc(`users/${recipientUid}/private/fcm`);
    const claim = await _claimNotification(notificationRef);
    if (claim.state === 'terminal') return null;
    if (claim.state === 'busy') {
      const error = Object.assign(new Error('Notification claim is busy'), {
        code: 'notification/claim-busy',
      });
      _logDelivery('error', {
        recipientUid,
        notificationId,
        pushStatus: 'processing',
        errorCode: error.code,
      });
      throw error;
    }

    const data = claim.data;
    let outcome;
    const operationalErrors = [];
    if (claim.state === 'delivery-unknown') {
      outcome = {
        pushStatus: 'failed',
        successCount: 0,
        failureCount: Number(data.pushDispatchTargetCount) || 0,
        retryCount: 0,
        errorCodes: ['notification/delivery-unknown'],
        staleTargets: [],
      };
    } else try {
      const sender = data.fromUid;
      if (
        sender &&
        sender !== recipientUid &&
        await _checkSpam(sender, recipientUid)
      ) {
        await notificationRef.delete();
        _logDelivery('info', {
          recipientUid,
          notificationId,
          type: data.type,
          pushStatus: 'spam-rejected',
        });
        return null;
      }

      const [profileSnap, fcmSnap] = await Promise.all([
        profileRef.get(),
        fcmRef.get(),
      ]);
      const profile = profileSnap.data() ?? {};

      if (data.type !== 'test' && isQuietTime(profile, nowDate())) {
        outcome = {
          pushStatus: 'suppressed',
          successCount: 0,
          failureCount: 0,
          retryCount: 0,
          errorCodes: [],
          staleTargets: [],
        };
      } else {
        const targets = _collectTokenTargets(
          fcmSnap.data() ?? {},
          profile.fcmToken,
        );
        if (targets.length === 0) {
          outcome = {
            pushStatus: 'no-token',
            successCount: 0,
            failureCount: 0,
            retryCount: 0,
            errorCodes: [],
            staleTargets: [],
          };
        } else {
          const payload = _notificationPayload(data, targets);
          await notificationRef.update({
            pushDispatchStartedAt: nowTimestamp(),
            pushDispatchTargetCount: targets.length,
          });
          outcome = await _deliverWithOneRetry(targets, payload);
          outcome.pushStatus = outcome.failureCount === 0 ? 'sent' : 'failed';
          try {
            await _cleanupStaleTokens(
              profileRef,
              fcmRef,
              outcome.staleTargets,
            );
          } catch (error) {
            operationalErrors.push(`cleanup:${_errorCode(error)}`);
          }
        }
      }
    } catch (error) {
      const errorCode = _errorCode(error);
      try {
        await notificationRef.update({
          pushOperationalError: `runtime:${errorCode}`,
        });
      } catch (persistenceError) {
        logger.error(JSON.stringify({
          event: 'notification_retryable_error_persistence',
          recipientUid,
          notificationId,
          type: data.type,
          errorCode,
          persistenceErrorCode: _errorCode(persistenceError),
        }));
      }
      _logDelivery('error', {
        recipientUid,
        notificationId,
        type: data.type,
        pushStatus: 'processing',
        errorCode,
      });
      throw error;
    }

    const persistedOperationalErrors = await _persistOutcomeWithRetry(
      notificationRef,
      outcome,
      operationalErrors,
      { recipientUid, notificationId, type: data.type },
    );
    const isError = outcome.pushStatus === 'failed' ||
      persistedOperationalErrors.length > 0;
    _logDelivery(isError ? 'error' : 'info', {
      recipientUid,
      notificationId,
      type: data.type,
      pushStatus: outcome.pushStatus,
      successCount: outcome.successCount,
      failureCount: outcome.failureCount,
      retryCount: outcome.retryCount,
      staleCount: outcome.staleTargets.length,
      errorCodes: outcome.errorCodes,
      operationalErrors: persistedOperationalErrors,
    });
    return null;
  }

  async function _claimNotification(notificationRef) {
    return db.runTransaction(async (transaction) => {
      const snap = await transaction.get(notificationRef);
      if (!snap.exists) return { state: 'terminal' };
      const data = snap.data() ?? {};
      if (TERMINAL_PUSH_STATUSES.has(data.pushStatus)) {
        return { state: 'terminal' };
      }
      const claimedAtMs = data.pushClaimedAt?.toMillis?.();
      if (
        data.pushStatus === 'processing' &&
        Number.isFinite(claimedAtMs) &&
        claimedAtMs > nowDate().getTime() - CLAIM_LEASE_MS
      ) {
        return { state: 'busy' };
      }
      transaction.update(notificationRef, {
        pushStatus: 'processing',
        pushClaimedAt: nowTimestamp(),
        pushClaimAttempt: (Number(data.pushClaimAttempt) || 0) + 1,
        pushError: deleteField(),
        pushOperationalError: deleteField(),
      });
      const dispatchStartedAtMs = data.pushDispatchStartedAt?.toMillis?.();
      return {
        state: Number.isFinite(dispatchStartedAtMs)
          ? 'delivery-unknown'
          : 'claimed',
        data,
      };
    });
  }

  async function _persistOutcome(notificationRef, {
    pushStatus,
    successCount,
    failureCount,
    retryCount,
    errorCodes = [],
  }, operationalErrors) {
    const fields = {
      pushStatus,
      pushedAt: nowTimestamp(),
      pushSuccessCount: successCount,
      pushFailureCount: failureCount,
      pushRetryCount: retryCount,
      pushError: errorCodes.length > 0
        ? errorCodes.join(',')
        : deleteField(),
      pushOperationalError: operationalErrors.length > 0
        ? operationalErrors.join(',')
        : deleteField(),
    };
    await notificationRef.update(fields);
  }

  async function _persistOutcomeWithRetry(
    notificationRef,
    outcome,
    operationalErrors,
    context,
  ) {
    try {
      await _persistOutcome(notificationRef, outcome, operationalErrors);
      return operationalErrors;
    } catch (error) {
      const retryErrors = [
        ...operationalErrors,
        `persistence:${_errorCode(error)}`,
      ];
      try {
        await _persistOutcome(notificationRef, outcome, retryErrors);
        return retryErrors;
      } catch (retryError) {
        logger.error(JSON.stringify({
          event: 'notification_finalize_failure',
          ...context,
          pushStatus: outcome.pushStatus,
          successCount: outcome.successCount,
          failureCount: outcome.failureCount,
          errorCodes: outcome.errorCodes,
          operationalErrors: retryErrors,
          finalizeErrorCode: _errorCode(retryError),
        }));
        throw retryError;
      }
    }
  }

  async function _checkSpam(sender, recipientUid) {
    try {
      const snap = await db.collection(`users/${recipientUid}/notifications`)
        .where('fromUid', '==', sender)
        .get();
      const dayAgo = nowDate().getTime() - 24 * 3600 * 1000;
      const recent = snap.docs.filter((doc) => {
        const createdAt = doc.createTime?.toMillis?.();
        return Number.isFinite(createdAt) && createdAt > dayAgo;
      }).length;
      return recent > SPAM_MAX_PER_DAY;
    } catch (error) {
      logger.error(JSON.stringify({
        event: 'notification_spam_check',
        senderUid: sender,
        recipientUid,
        errorCode: _errorCode(error),
      }));
      throw error;
    }
  }

  async function _deliverWithOneRetry(targets, payload) {
    const firstResponses = await _sendOrFailures(payload, targets.length);
    const finalResponses = [...firstResponses];
    const retryIndexes = [];
    firstResponses.forEach((response, index) => {
      if (!response.success && TRANSIENT_ERROR_CODES.has(_responseCode(response))) {
        retryIndexes.push(index);
      }
    });

    if (retryIndexes.length > 0) {
      const retryTargets = retryIndexes.map((index) => targets[index]);
      const retryPayload = {
        ...payload,
        tokens: retryTargets.map((target) => target.token),
      };
      const retryResponses = await _sendOrFailures(
        retryPayload,
        retryTargets.length,
      );
      retryIndexes.forEach((targetIndex, retryIndex) => {
        finalResponses[targetIndex] = retryResponses[retryIndex];
      });
    }

    let successCount = 0;
    const errorCodes = [];
    const staleTargets = [];
    finalResponses.forEach((response, index) => {
      if (response.success) {
        successCount++;
        return;
      }
      const code = _responseCode(response);
      if (!errorCodes.includes(code)) errorCodes.push(code);
      if (STALE_ERROR_CODES.has(code)) staleTargets.push(targets[index]);
    });
    return {
      successCount,
      failureCount: targets.length - successCount,
      retryCount: retryIndexes.length > 0 ? 1 : 0,
      errorCodes,
      staleTargets,
    };
  }

  async function _sendOrFailures(payload, expectedCount) {
    try {
      const result = await messaging.sendEachForMulticast(payload);
      return Array.from({ length: expectedCount }, (_, index) => {
        return result.responses[index] ?? {
          success: false,
          error: { code: 'messaging/unknown' },
        };
      });
    } catch (error) {
      return Array.from({ length: expectedCount }, () => ({
        success: false,
        error: { code: _errorCode(error) },
      }));
    }
  }

  async function _cleanupStaleTokens(profileRef, fcmRef, staleTargets) {
    if (staleTargets.length === 0) return;
    const staleTokens = new Set(staleTargets.map((target) => target.token));
    await db.runTransaction(async (transaction) => {
      const fcmSnap = await transaction.get(fcmRef);
      const profileSnap = await transaction.get(profileRef);
      const fcm = fcmSnap.data() ?? {};
      const profile = profileSnap.data() ?? {};
      const fcmUpdates = {};
      const profileUpdates = {};

      for (const [id, installation] of Object.entries(fcm.installations ?? {})) {
        if (staleTokens.has(installation?.token)) {
          fcmUpdates[`installations.${id}`] = deleteField();
        }
      }
      if (staleTokens.has(fcm.token)) fcmUpdates.token = deleteField();
      if (staleTokens.has(profile.fcmToken)) {
        profileUpdates.fcmToken = deleteField();
      }

      if (fcmSnap.exists && Object.keys(fcmUpdates).length > 0) {
        transaction.update(fcmRef, fcmUpdates);
      }
      if (profileSnap.exists && Object.keys(profileUpdates).length > 0) {
        transaction.update(profileRef, profileUpdates);
      }
    });
  }

  const HOURLY_PREFS = [
    'notifyMorningColleagues',
    'notifyWeeklyRecap',
    'notifyPayday',
  ];

  const HOURLY_FIELDS = [
    ...HOURLY_PREFS,
    'morningColleaguesHour',
    'weeklyRecapDay',
    'weeklyRecapHour',
    'paydayDay',
    'mealVoucherThresholdMins',
  ];

  async function hourlyNotifications() {
    const now = nowDate();
    const hour = now.getHours();
    const weekday = now.getDay();
    const dayOfMonth = now.getDate();
    const todayId = localDateId(now);
    // Una query per preferenza invece di uno scan di `users`: a ogni ora
    // leggiamo solo chi ha davvero una notifica oraria attiva, non l'intera
    // base utenti (erano N letture x 24 al giorno, con N in crescita).
    // I flag sono booleani su un singolo campo: l'indice e' automatico.
    const snaps = await Promise.all(
      HOURLY_PREFS.map((pref) => db.collection('users')
        .where(pref, '==', true)
        .select(...HOURLY_FIELDS)
        .get()),
    );
    // Chi ha piu' preferenze attive compare in piu' query: la mappa deduplica.
    const profiles = new Map();
    for (const snap of snaps) {
      for (const userDoc of snap.docs) profiles.set(userDoc.id, userDoc.data());
    }
    const tasks = [];

    for (const [uid, profile] of profiles) {
      if (
        profile.notifyMorningColleagues &&
        hour === (profile.morningColleaguesHour ?? 9)
      ) {
        tasks.push(_isolate(
          () => _createMorningNotification(uid, now),
          { job: 'hourlyNotifications', uid, type: 'morning_colleagues' },
        ));
      }

      if (profile.notifyWeeklyRecap) {
        const recapDay = profile.weeklyRecapDay ?? 5;
        const recapHour = profile.weeklyRecapHour ?? 18;
        const jsDay = recapDay === 7 ? 0 : recapDay;
        if (weekday === jsDay && hour === recapHour) {
          tasks.push(_isolate(
            () => _createWeeklyRecap(
              uid,
              now,
              profile.mealVoucherThresholdMins ?? 380,
            ),
            { job: 'hourlyNotifications', uid, type: 'weekly_recap' },
          ));
        }
      }

      if (
        profile.notifyPayday &&
        dayOfMonth === (profile.paydayDay ?? 23) &&
        hour === 8
      ) {
        tasks.push(_isolate(
          () => _createNotification(uid, `payday-${todayId.slice(0, 7)}`, {
            type: 'payday',
            route: '/salary',
            title: '💶 Stipendio in arrivo',
            body: 'Oggi è il giorno dell\'accredito. Calma e decoro.',
          }),
          { job: 'hourlyNotifications', uid, type: 'payday' },
        ));
      }
    }
    await _waitForIsolated(tasks);
  }

  async function _createMorningNotification(uid, now) {
    const colleaguesSnap = await db.collection(`users/${uid}/colleagues`).get();
    const colleagueUids = colleaguesSnap.docs.map((doc) => doc.id);
    if (colleagueUids.length === 0) return false;
    const profiles = await db.getAll(
      ...colleagueUids.map((colleagueUid) => db.doc(`users/${colleagueUid}`)),
      { fieldMask: ['currentStatus', 'statusDate', 'isPrivate'] },
    );
    const todayId = localDateId(now);
    let inOffice = 0;
    let remote = 0;
    for (const profileSnap of profiles) {
      const profile = profileSnap.data();
      if (!profile || profile.statusDate !== todayId) continue;
      // L'Admin SDK ignora le regole: senza questo, un profilo "incognito"
      // continuerebbe a comparire nel conteggio dei colleghi di oggi, che è
      // proprio la presenza che ha chiesto di non condividere (ADR-0019).
      if (profile.isPrivate === true) continue;
      if (profile.currentStatus === 'working') inOffice++;
      else if (profile.currentStatus === 'remote') remote++;
    }
    if (inOffice + remote === 0) return false;
    let body = `${inOffice} in ufficio`;
    if (remote > 0) body += `, ${remote} in smart working`;
    return _createNotification(uid, `morning-${todayId}`, {
      type: 'morning_colleagues',
      route: '/social',
      title: '👥 Colleghi oggi',
      body,
    });
  }

  async function _createWeeklyRecap(uid, now, mealVoucherThresholdMins) {
    const { startId, endId } = weekDateRange(now);
    const snap = await db.collection(`users/${uid}/timesheets`)
      .where('__name__', '>=', startId)
      .where('__name__', '<=', endId)
      .get();
    let workedMins = 0;
    let overtimeMins = 0;
    let mealVouchers = 0;
    for (const timesheetDoc of snap.docs) {
      const timesheet = timesheetDoc.data();
      if (timesheet.requestStatus === 'requested') continue;
      workedMins += Number(timesheet.netWorkedMins) || 0;
      overtimeMins += Number(timesheet.extraMins) || 0;
      if (mealMinutes(timesheet) >= mealVoucherThresholdMins) mealVouchers++;
    }
    overtimeMins = Math.max(0, overtimeMins);
    return _createNotification(uid, `weekly-${startId}`, {
      type: 'weekly_recap',
      route: '/stats',
      title: '📊 Recap settimana',
      body: `Lavorato: ${formatMinutes(workedMins)} · ` +
        `OT: ${formatMinutes(overtimeMins)} · Buoni: ${mealVouchers}`,
    });
  }

  async function exitReminders() {
    const now = nowTimestamp();
    const due = await db.collectionGroup('activeTimer')
      .where('reminderAt', '<=', now)
      .limit(100)
      .get();
    await _waitForIsolated(due.docs
      .filter((timerDoc) => timerDoc.id === 'state')
      .map((timerDoc) => _isolate(
        () => _claimExitReminder(timerDoc.ref, now),
        { job: 'exitReminders', path: timerDoc.ref.path },
      )));
  }

  async function _claimExitReminder(timerRef, now) {
    const userRef = timerRef.parent.parent;
    if (!userRef) return false;
    return db.runTransaction(async (transaction) => {
      const timerSnap = await transaction.get(timerRef);
      if (!timerSnap.exists) return false;
      const timer = timerSnap.data() ?? {};
      if (
        typeof timer.reminderAt?.toMillis !== 'function' ||
        timer.reminderAt.toMillis() > now.toMillis() ||
        typeof timer.date !== 'string'
      ) {
        return false;
      }
      const notificationRef = db.doc(
        `users/${userRef.id}/notifications/exit-${timer.date}`,
      );
      const notificationSnap = await transaction.get(notificationRef);
      transaction.update(timerRef, {
        reminderAt: deleteField(),
        reminderClaimedAt: nowTimestamp(),
      });
      if (!notificationSnap.exists) {
        transaction.create(notificationRef, {
          type: 'exit_reminder',
          route: '/dashboard',
          title: 'Uscita prevista',
          body: `Tra ${timer.reminderLeadMins ?? 15} min finisce il tuo turno.`,
          sentAt: nowTimestamp(),
          status: 'info',
          read: false,
        });
      }
      return !notificationSnap.exists;
    });
  }

  async function onTimesheetWritten(event) {
    if (!event.data?.after.exists) return null;
    const { uid, dateId } = event.params;
    if (!/^\d{4}-\d{2}-\d{2}$/.test(dateId)) return null;
    const profileSnap = await db.doc(`users/${uid}`).get();
    const thresholdHours = Number(profileSnap.data()?.monthlyOtAlertHours) || 0;
    if (thresholdHours <= 0) return null;
    const monthId = dateId.slice(0, 7);
    const timesheets = await db.collection(`users/${uid}/timesheets`)
      .where('__name__', '>=', `${monthId}-01`)
      .where('__name__', '<=', `${monthId}-31`)
      .get();
    // Le uscite anticipate scalano la maggior presenza del mese (ADR-0020).
    const overtimeMins = timesheets.docs.reduce((total, timesheetDoc) => {
      const timesheet = timesheetDoc.data();
      if (timesheet.requestStatus === 'requested') return total;
      return total + (Number(timesheet.extraMins) || 0);
    }, 0);
    if (overtimeMins < thresholdHours * 60) return null;
    await _createNotification(uid, `overtime-${monthId}`, {
      type: 'overtime_threshold',
      route: '/stats',
      title: '🔔 Soglia straordinari raggiunta',
      body: `Hai raggiunto ${formatMinutes(overtimeMins)} di straordinario questo mese.`,
    });
    return null;
  }

  async function _createNotification(uid, id, fields) {
    try {
      await db.doc(`users/${uid}/notifications/${id}`).create({
        ...fields,
        sentAt: nowTimestamp(),
        status: 'info',
        read: false,
      });
      return true;
    } catch (error) {
      if (error.code === 6 || error.code === 'already-exists') return false;
      throw error;
    }
  }

  async function _isolate(operation, context) {
    try {
      return await operation();
    } catch (error) {
      logger.error(JSON.stringify({
        event: 'notification_job_error',
        ...context,
        errorCode: _errorCode(error),
      }));
      throw error;
    }
  }

  async function _waitForIsolated(tasks) {
    const results = await Promise.allSettled(tasks);
    const failure = results.find((result) => result.status === 'rejected');
    if (failure) throw failure.reason;
  }

  function _logDelivery(level, details) {
    logger[level](JSON.stringify({ event: 'notification_delivery', ...details }));
  }

  return {
    exitReminders,
    hourlyNotifications,
    onNotificationCreated,
    onTimesheetWritten,
  };
}

// Stessa regola di DailyTimesheet.mealMins nell'app: il portale equipara al
// lavoro assemblea e servizio esterno (ADR-0020).
const MEAL_LEAVE_KINDS = new Set(['assembly', 'external_service']);

function mealMinutes(timesheet) {
  const segments = Array.isArray(timesheet.segments) ? timesheet.segments : [];
  return segments
    .filter((s) => s?.type === 'leave' && MEAL_LEAVE_KINDS.has(s.absenceKind))
    .reduce((total, s) => {
      const span = (Date.parse(s.end) - Date.parse(s.start)) / 60000;
      return total + (span > 0 ? Math.round(span) : Number(s.mins) || 0);
    }, Number(timesheet.netWorkedMins) || 0);
}

function _notificationPayload(data, targets) {
  const route = routeForNotification(data);
  const { title, body } = contentForNotification(data);
  return {
    tokens: targets.map((target) => target.token),
    notification: { title, body },
    data: { type: data.type ?? '', route, fromUid: data.fromUid ?? '' },
    android: {
      notification: {
        channelId: 'chigio_notifications',
        priority: 'high',
        sound: 'default',
      },
    },
    apns: { payload: { aps: { badge: 1, sound: 'default' } } },
    webpush: {
      notification: {
        icon: 'https://chigiotime.web.app/icons/web-app-manifest-192x192.png',
      },
      fcmOptions: { link: `https://chigiotime.web.app/#${route}` },
    },
  };
}

function _collectTokenTargets(fcmData, legacyUserToken) {
  const byToken = new Map();
  const add = (token, alias) => {
    if (typeof token !== 'string' || token.length === 0) return;
    let target = byToken.get(token);
    if (!target) {
      target = { token, aliases: [] };
      byToken.set(token, target);
    }
    target.aliases.push(alias);
  };
  for (const [id, value] of Object.entries(fcmData.installations ?? {})) {
    add(value?.token, { kind: 'installation', id });
  }
  add(fcmData.token, { kind: 'legacy-private' });
  add(legacyUserToken, { kind: 'legacy-user' });
  return [...byToken.values()];
}

function _responseCode(response) {
  return response.error?.code ?? 'messaging/unknown';
}

function _errorCode(error) {
  return error?.code ?? 'messaging/unknown';
}

module.exports = { createNotificationRuntime };
