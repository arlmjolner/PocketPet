import React, { useEffect, useRef, useState } from 'react';
import { KeyboardAvoidingView, Modal, Platform, ScrollView, Share, StyleSheet, Text, TextInput, View } from 'react-native';
import { SafeAreaView } from 'react-native-safe-area-context';
import { useSQLiteContext } from 'expo-sqlite';
import AI from '../modules/pocket-ai';
import type { Event } from './calendar';
import { meetingKey, meetingName, messagePrompt, messageTemplate } from './meeting';
import type { Task } from './storage';
import { Action, Card, Copy, Heading, Title, palette, styles } from './ui';

type MessageDraft = { meeting: string; key: string; task: string; body: string; manual: boolean };

export function NextMeeting({ event, tasks, aiReady, busy }: {
  event?: Event;
  tasks: Task[];
  aiReady: boolean;
  busy: boolean;
}) {
  const db = useSQLiteContext();
  const key = event ? meetingKey(event) : undefined;
  const [link, setLink] = useState<{ key: string; taskId: number | null }>();
  const [choosing, setChoosing] = useState<string>();
  const [draft, setDraft] = useState<MessageDraft | null>(null);
  const [error, setError] = useState('');
  const [working, setWorking] = useState(false);
  const lock = useRef(false);

  useEffect(() => {
    if (!key) return;
    let active = true;
    setError('');
    db.getFirstAsync<{ task_id: number }>('SELECT task_id FROM meeting_tasks WHERE meeting_key = ?', key)
      .then(row => { if (active) setLink({ key, taskId: row?.task_id ?? null }); })
      .catch(() => {
        if (active) {
          setLink({ key, taskId: null });
          setError('Couldn’t load the linked task. You can choose it again.');
        }
      });
    return () => { active = false; };
  }, [db, key]);

  async function perform(action: () => Promise<void>) {
    if (lock.current) return;
    lock.current = true;
    setWorking(true);
    setError('');
    try {
      await action();
    } catch (reason) {
      setError(reason instanceof Error ? reason.message : String(reason));
    } finally {
      lock.current = false;
      setWorking(false);
    }
  }

  const openTasks = tasks.filter(task => !task.done);
  const linked = link?.key === key ? openTasks.find(task => task.id === link?.taskId) : undefined;
  const disabled = busy || working;

  function updateLink(taskId: number | null) {
    if (!key) return;
    return perform(async () => {
      if (taskId === null) {
        await db.runAsync('DELETE FROM meeting_tasks WHERE meeting_key = ?', key);
      } else {
        await db.runAsync(`
          INSERT INTO meeting_tasks(meeting_key, task_id) VALUES (?, ?)
          ON CONFLICT(meeting_key) DO UPDATE SET task_id = excluded.task_id
        `, key, taskId);
      }
      setLink({ key, taskId });
      setChoosing(undefined);
    });
  }

  function prepareMessage() {
    if (!event || !key || !linked) return;
    return perform(async () => {
      let body = '';
      if (AI && aiReady) {
        try {
          body = (await AI.respond(messagePrompt(event, linked.body))).trim();
        } catch {
          // The editable template remains available if local generation fails.
        }
      }
      setDraft({
        meeting: meetingName(event), key, task: linked.body,
        body: body.slice(0, 4000) || messageTemplate(event), manual: !body,
      });
    });
  }

  return <>
    {event && key && <Card>
      <Copy muted>{meetingName(event)} · {new Date(event.startDate).toLocaleString()}</Copy>
      {linked ? <>
        <Heading>{linked.body}</Heading>
        <Copy muted>Task linked to this meeting</Copy>
        <Action label={working ? 'Preparing…' : 'Draft message'} tone="primary" disabled={disabled}
          onPress={prepareMessage} />
        {choosing !== key && <Action label="Change linked task" tone="quiet" disabled={disabled} onPress={() => setChoosing(key)} />}
      </> : <>
        <Heading>Before your next meeting</Heading>
        {openTasks.length > 0
          ? choosing !== key && <Action label="Choose one task" tone="primary" disabled={disabled || link?.key !== key} onPress={() => setChoosing(key)} />
          : <Copy muted>Add a task in Plan to link it here.</Copy>}
      </>}
      {choosing === key && <View style={layout.list}>
        {openTasks.map(task => <Action key={task.id} label={task.body} disabled={disabled}
          onPress={() => updateLink(task.id)} />)}
        {linked && <Action label="Remove link" tone="quiet" disabled={disabled} onPress={() => updateLink(null)} />}
        <Action label="Cancel" tone="quiet" disabled={disabled} onPress={() => setChoosing(undefined)} />
      </View>}
      {!!error && !draft && <Text accessibilityRole="alert" style={styles.alert}>{error}</Text>}
    </Card>}
    <Modal visible={draft !== null} animationType="none" presentationStyle="pageSheet" onRequestClose={() => {
      if (!working) setDraft(null);
    }}>
      {draft && <SafeAreaView style={layout.sheet}>
        <KeyboardAvoidingView style={layout.fill} behavior={Platform.OS === 'ios' ? 'padding' : undefined}>
          <ScrollView contentContainerStyle={layout.content} keyboardShouldPersistTaps="handled">
            <Title>Draft message</Title>
            <Copy muted>{draft.meeting} · {draft.task}</Copy>
            {draft.key !== key && <Text accessibilityRole="alert" style={styles.alert}>Your next meeting changed. Check the draft before sharing.</Text>}
            {draft.manual && <Copy muted>Local AI couldn’t draft this. Add your message below.</Copy>}
            <TextInput accessibilityLabel="Message draft" value={draft.body} multiline
              onChangeText={body => setDraft(current => current ? { ...current, body } : current)}
              editable={!working} maxLength={4000} style={[styles.field, styles.editor]} keyboardAppearance="dark" />
            <Action label="Share draft" tone="primary" disabled={working || !draft.body.trim()}
              onPress={() => perform(async () => { await Share.share({ message: draft.body.trim() }); })} />
            <Action label="Close" tone="quiet" disabled={working} onPress={() => setDraft(null)} />
            {!!error && <Text accessibilityRole="alert" style={styles.alert}>{error}</Text>}
          </ScrollView>
        </KeyboardAvoidingView>
      </SafeAreaView>}
    </Modal>
  </>;
}

const layout = StyleSheet.create({
  sheet: { flex: 1, backgroundColor: palette.canvas },
  fill: { flex: 1 },
  content: { padding: 20, gap: 14 },
  list: { gap: 8 },
});
