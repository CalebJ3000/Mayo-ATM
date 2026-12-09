import React, { useState, useEffect, useCallback } from 'react';
import { useNavigate } from 'react-router-dom';
import { useKiosk } from '../context/KioskContext';
import { OnScreenKeyboard } from '../components/OnScreenKeyboard';
import { Wrench, LogOut, TestTubes, Pill, PackagePlus, PackageMinus, RotateCw, Loader2 } from 'lucide-react';
import clsx from 'clsx';

export const ServiceScreen = () => {
  const navigate = useNavigate();
  const { adminToken, adminApi, setAdminToken } = useKiosk();
  const [racks, setRacks] = useState([]);
  const [busy, setBusy] = useState('');
  const [notice, setNotice] = useState('');
  const [editing, setEditing] = useState(null); // { rack, name, type, count, field }

  const refresh = useCallback(async () => {
    const r = await adminApi('/api/admin/racks');
    if (r.reason === 'admin_expired') { setAdminToken(''); navigate('/'); return; }
    if (r.racks) setRacks(r.racks);
  }, [adminApi, navigate, setAdminToken]);

  useEffect(() => {
    if (!adminToken) { navigate('/'); return; }
    refresh();
  }, [adminToken, navigate, refresh]);

  const exit = async () => {
    await adminApi('/api/admin/logout', {});
    setAdminToken('');
    navigate('/');
  };

  const startEdit = (v) =>
    setEditing({ rack: v.rack, name: v.name, type: v.type || 'medication', count: String(v.loaded ? v.count : ''), field: 'name' });

  const save = async () => {
    const e = editing;
    const r = await adminApi('/api/admin/load', { rack: e.rack, name: e.name, type: e.type, count: Number(e.count || 0) });
    setNotice(r.success ? `Rack ${e.rack} saved.` : (r.message || 'Could not save.'));
    if (r.success) setEditing(null);
    refresh();
  };

  const unload = async (v) => {
    const r = await adminApi('/api/admin/unload', { rack: v.rack });
    setNotice(r.strandedCodes ? `Rack ${v.rack} emptied. ${r.strandedCodes} issued code(s) for it can no longer be used.` : `Rack ${v.rack} emptied.`);
    refresh();
  };

  const testSpin = async (v) => {
    setBusy(`spin${v.rack}`);
    setNotice(`Spinning rack ${v.rack}... it stops when its limit switch trips.`);
    const r = await adminApi('/api/admin/test', { rack: v.rack });
    setNotice(r.success ? `Rack ${v.rack}: limit switch tripped. OK.` : `Rack ${v.rack}: switch NOT tripped (check wiring / paddle).`);
    setBusy('');
  };

  const typeBtn = (value, label, Icon) => (
    <button type="button" onClick={() => setEditing({ ...editing, type: value })}
      className={clsx('touch-btn flex-1 h-16 rounded-2xl border-4 font-black text-lg flex items-center justify-center gap-2',
        editing.type === value ? 'bg-kiosk-blue text-white border-kiosk-blue' : 'bg-white text-kiosk-dark border-kiosk-gray-border')}>
      <Icon className="w-6 h-6" /> {label}
    </button>
  );

  if (editing) {
    const f = editing.field;
    const setField = (fn) => setEditing({ ...editing, [f]: fn(editing[f]) });
    const key = (c) => setField((v) => (f === 'count' ? (/^\d$/.test(c) ? (v + c).slice(0, 3) : v) : (v + c).slice(0, 60)));
    return (
      <div className="w-full h-full flex flex-col p-6 gap-4 max-w-5xl mx-auto select-none overflow-y-auto">
        <h1 className="text-3xl font-black text-kiosk-dark">Rack {editing.rack}: load / restock</h1>
        <div className="flex gap-3">{typeBtn('test_kit', 'Test kit', TestTubes)}{typeBtn('medication', 'Treatment', Pill)}</div>
        <div className="grid grid-cols-3 gap-3">
          <button type="button" onClick={() => setEditing({ ...editing, field: 'name' })}
            className={clsx('col-span-2 text-left rounded-2xl border-4 p-3', f === 'name' ? 'border-kiosk-blue bg-blue-50' : 'border-kiosk-gray-border')}>
            <div className="text-xs font-bold uppercase text-kiosk-gray">Name shown to the app (e.g. Covid-19 Test Strip)</div>
            <div className="text-2xl font-black min-h-[2rem]">{editing.name || '...'}</div>
          </button>
          <button type="button" onClick={() => setEditing({ ...editing, field: 'count' })}
            className={clsx('text-left rounded-2xl border-4 p-3', f === 'count' ? 'border-kiosk-blue bg-blue-50' : 'border-kiosk-gray-border')}>
            <div className="text-xs font-bold uppercase text-kiosk-gray">How many in rack</div>
            <div className="text-2xl font-black min-h-[2rem]">{editing.count || '0'}</div>
          </button>
        </div>
        <OnScreenKeyboard onKey={key} onBackspace={() => setField((v) => v.slice(0, -1))} onClear={() => setField(() => '')} />
        <div className="flex gap-3 mt-auto">
          <button type="button" onClick={() => setEditing(null)} className="touch-btn flex-1 h-16 rounded-2xl border-4 border-kiosk-gray-border font-black text-xl">Cancel</button>
          <button type="button" onClick={save} disabled={!editing.name.trim()}
            className="touch-btn flex-1 h-16 rounded-2xl bg-kiosk-green text-white font-black text-xl disabled:opacity-40">Save rack</button>
        </div>
      </div>
    );
  }

  return (
    <div className="w-full h-full flex flex-col p-6 gap-4 max-w-6xl mx-auto select-none overflow-y-auto">
      <div className="flex items-center justify-between">
        <h1 className="text-3xl font-black text-kiosk-dark flex items-center gap-3"><Wrench className="w-8 h-8" /> Service mode</h1>
        <button type="button" onClick={exit} className="touch-btn h-14 px-6 rounded-2xl bg-kiosk-dark text-white font-black text-lg flex items-center gap-2">
          <LogOut className="w-5 h-5" /> Exit
        </button>
      </div>
      {notice && <div className="rounded-xl bg-blue-50 border border-blue-200 p-3 font-bold text-kiosk-dark">{notice}</div>}
      <div className="grid grid-cols-2 gap-4">
        {racks.map((v) => (
          <div key={v.rack} className="rounded-3xl border-4 border-kiosk-gray-border p-4 bg-white space-y-2">
            <div className="flex items-center justify-between">
              <span className="text-xl font-black">Rack {v.rack}</span>
              {v.loaded && <span className={clsx('px-3 py-1 rounded-full text-xs font-black uppercase', v.type === 'test_kit' ? 'bg-blue-100 text-kiosk-blue' : 'bg-amber-100 text-amber-700')}>{v.type === 'test_kit' ? 'Test kit' : 'Treatment'}</span>}
            </div>
            <div className="text-2xl font-black min-h-[2rem]">{v.loaded ? v.name : <span className="text-kiosk-gray">Empty</span>}</div>
            {v.loaded && <div className="font-bold text-kiosk-gray">{v.count} in rack, {v.reserved} reserved by codes, {v.available} available to the app</div>}
            <div className="flex gap-2 pt-1">
              <button type="button" onClick={() => startEdit(v)} className="touch-btn flex-1 h-14 rounded-xl bg-kiosk-blue text-white font-black flex items-center justify-center gap-2"><PackagePlus className="w-5 h-5" />{v.loaded ? 'Restock' : 'Load'}</button>
              {v.loaded && <button type="button" onClick={() => unload(v)} className="touch-btn flex-1 h-14 rounded-xl bg-kiosk-red-light border-2 border-kiosk-red text-kiosk-red font-black flex items-center justify-center gap-2"><PackageMinus className="w-5 h-5" />Unload</button>}
              <button type="button" onClick={() => testSpin(v)} disabled={!!busy} className="touch-btn h-14 px-4 rounded-xl border-2 border-kiosk-gray-border font-black flex items-center justify-center gap-2">
                {busy === `spin${v.rack}` ? <Loader2 className="w-5 h-5 animate-spin" /> : <RotateCw className="w-5 h-5" />}Test
              </button>
            </div>
          </div>
        ))}
      </div>
    </div>
  );
};
