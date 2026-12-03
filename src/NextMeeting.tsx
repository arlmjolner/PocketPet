import React, { useEffect, useRef, useState } from 'react';
import { Button, Modal, Pressable, ScrollView, Share, StyleSheet, Text, TextInput, View } from 'react-native';
import { SafeAreaView } from 'react-native-safe-area-context';
import { useSQLiteContext } from 'expo-sqlite';
import AI from '../modules/pocket-ai';
import type { Event } from './calendar';
import { meetingKey, meetingName, messagePrompt, messageTemplate } from './meeting';
import type { Task } from './storage';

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
    {event && key && <View style={styles.card}>
      <Text style={styles.context}>{meetingName(event)} · {new Date(event.startDate).toLocaleString()}</Text>
      {linked ? <>
        <Text accessibilityRole="header" style={styles.title}>{linked.body}</Text>
        <Text style={styles.context}>Task linked to this meeting</Text>
        <Pressable accessibilityRole="button" disabled={disabled} onPress={prepareMessage}
          style={[styles.primary, disabled && styles.disabled]}>
          <Text style={styles.primaryText}>{working ? 'Preparing…' : 'Draft message'}</Text>
        </Pressable>
        <Button title="Change linked task" disabled={disabled} onPress={() => setChoosing(key)} />
      </> : <>
        <Text accessibilityRole="header" style={styles.title}>Before your next meeting</Text>
        {openTasks.length > 0
          ? <Button title="Choose one task" disabled={disabled || link?.key !== key} onPress={() => setChoosing(key)} />
          : <Text style={styles.context}>Add an open task below to link it here.</Text>}
      </>}
      {choosing === key && <View style={styles.list}>
        {openTasks.map(task => <Button key={task.id} title={task.body} disabled={disabled}
          onPress={() => updateLink(task.id)} />)}
        {linked && <Button title="Remove link" disabled={disabled} onPress={() => updateLink(null)} />}
        <Button title="Cancel" disabled={disabled} onPress={() => setChoosing(undefined)} />
      </View>}
      {!!error && !draft && <Text accessibilityRole="alert">{error}</Text>}
    </View>}
    <Modal visible={draft !== null} animationType="none" presentationStyle="pageSheet" onRequestClose={() => {
      if (!working) setDraft(null);
    }}>
      {draft && <SafeAreaView style={styles.sheet}>
        <ScrollView contentContainerStyle={styles.sheetContent} keyboardShouldPersistTaps="handled">
          <Text accessibilityRole="header" style={styles.title}>Draft message</Text>
          <Text style={styles.context}>{draft.meeting} · {draft.task}</Text>
          {draft.key !== key && <Text accessibilityRole="alert">Your next meeting changed. Check the draft before sharing.</Text>}
          {draft.manual && <Text style={styles.context}>Local AI couldn’t draft this. Add your message below.</Text>}
          <TextInput accessibilityLabel="Message draft" value={draft.body} multiline
            onChangeText={body => setDraft(current => current ? { ...current, body } : current)}
            editable={!working} maxLength={4000} style={styles.editor} />
          <Pressable accessibilityRole="button" disabled={working || !draft.body.trim()}
            onPress={() => perform(async () => { await Share.share({ message: draft.body.trim() }); })}
            style={[styles.primary, (working || !draft.body.trim()) && styles.disabled]}>
            <Text style={styles.primaryText}>Share draft</Text>
          </Pressable>
          <Button title="Close" disabled={working} onPress={() => setDraft(null)} />
          {!!error && <Text accessibilityRole="alert">{error}</Text>}
        </ScrollView>
      </SafeAreaView>}
    </Modal>
  </>;
}

const styles = StyleSheet.create({
  card: { backgroundColor: '#ffffff', padding: 18, borderRadius: 16, gap: 8 },
  list: { gap: 6 },
  context: { color: '#496451', fontSize: 14 },
  title: { color: '#17251d', fontSize: 23, fontWeight: '700' },
  primary: { minHeight: 44, padding: 12, borderRadius: 10, backgroundColor: '#204e37', justifyContent: 'center' },
  disabled: { opacity: 0.6 },
  primaryText: { color: '#ffffff', fontWeight: '600', textAlign: 'center' },
  sheet: { flex: 1, backgroundColor: '#f5f0e5' },
  sheetContent: { padding: 20, gap: 12 },
  editor: { minHeight: 180, padding: 14, fontSize: 16, backgroundColor: '#ffffff', borderRadius: 10, textAlignVertical: 'top' },
});
