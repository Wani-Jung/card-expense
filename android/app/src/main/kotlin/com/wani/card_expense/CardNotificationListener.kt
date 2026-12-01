package com.wani.card_expense

import android.app.Notification
import android.content.ComponentName
import android.content.Context
import android.os.Bundle
import android.service.notification.NotificationListenerService
import android.service.notification.StatusBarNotification

/**
 * 메시지 앱 알림 감지. 문자 권한 없이 실시간으로 승인 문자를 잡는 유일한 통로다.
 * 알림 제목(발신자 번호)이나 본문 카드번호로 대상인지 판정한다. 중복은 CardSms.handle 에서 걸러진다.
 */
class CardNotificationListener : NotificationListenerService() {
    companion object {
        /** 시스템에 이 리스너를 다시 연결해 달라고 요청한다. 실패해도(권한 없음 등) 조용히 넘어간다 */
        fun rebind(ctx: Context) {
            try {
                NotificationListenerService.requestRebind(ComponentName(ctx, CardNotificationListener::class.java))
            } catch (_: Exception) {
            }
        }
    }

    /**
     * 연결이 끊기면(앱 업데이트·시스템 정리 등) 바로 다시 연결을 요청한다(2.1.7).
     * 이게 없으면 알림 접근은 켜져 있는데도 재부팅이나 권한 껐다 켜기 전까지 실시간 감지가 멈춘다.
     */
    override fun onListenerDisconnected() {
        super.onListenerDisconnected()
        rebind(this)
    }

    override fun onNotificationPosted(sbn: StatusBarNotification) {
        if (sbn.packageName == packageName) return
        if (!CardSms.useListener(this)) return // 권한 설정에서 '앱에서 사용'을 끈 상태
        val extras = sbn.notification?.extras ?: return
        val title = extras.getCharSequence(Notification.EXTRA_TITLE)?.toString()
        // (본문, 받은 시각, 보낸 사람)
        val texts = mutableListOf<Triple<String, Long, String?>>()

        // MessagingStyle: 대화방 알림에 여러 문자가 묶여 있으면 하나씩 따로 본다.
        @Suppress("DEPRECATION")
        val messages = extras.getParcelableArray(Notification.EXTRA_MESSAGES)
        messages?.forEach { m ->
            val b = m as? Bundle ?: return@forEach
            val t = b.getCharSequence("text")?.toString() ?: return@forEach
            val sender = b.getCharSequence("sender")?.toString() ?: title
            texts += Triple(t, b.getLong("time", sbn.postTime), sender)
        }
        if (texts.isEmpty()) {
            extras.getCharSequenceArray(Notification.EXTRA_TEXT_LINES)?.forEach {
                texts += Triple(it.toString(), sbn.postTime, title)
            }
        }
        if (texts.isEmpty()) {
            val t = extras.getCharSequence(Notification.EXTRA_BIG_TEXT)
                ?: extras.getCharSequence(Notification.EXTRA_TEXT)
            if (t != null) texts += Triple(t.toString(), sbn.postTime, title)
        }
        for ((t, ts, sender) in texts) CardSms.handle(this, t, ts, sender)
    }
}
