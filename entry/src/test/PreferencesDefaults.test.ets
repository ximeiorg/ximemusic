/*
 * Xime Music — HarmonyOS port of Gramophone (GPL-3.0-or-later).
 * Copyright (C) 2025 The Gramophone authors
 *
 * This program is free software: you can redistribute it and/or modify
 * it under the terms of the GNU General Public License as published by
 * the Free Software Foundation, either version 3 of the License, or
 * (at your option) any later version.
 *
 * This program is distributed in the hope that it will be useful,
 * but WITHOUT ANY WARRANTY; without even the implied warranty of
 * MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
 * GNU General Public License for more details.
 *
 * You should have received a copy of the GNU General Public License
 * along with this program.  If not, see <https://www.gnu.org/licenses/>.
 */

import { describe, it, expect } from '@ohos/hypium';
import {
  PREF_BOOL_DEFAULTS,
  PREF_INT_DEFAULTS,
  PREF_STR_DEFAULTS,
  PREF_STRSET_DEFAULTS,
  PrefBoolKey,
  PrefIntKey,
  PrefStrKey,
  PrefStrSetKey,
  PreferencesManager
} from '../main/ets/data/PreferencesManager';

/**
 * 默认值表单测：对照移植计划附录 A。
 * 不依赖设备存储：未 init 时读取应回退默认值。
 */
export default function preferencesDefaultsTest() {
  describe('preferencesDefaults', () => {
    it('boolDefaultsMatchAppendixA', 0, () => {
      expect(PREF_BOOL_DEFAULTS.get(PrefBoolKey.PURE_DARK)).assertEqual(false);
      expect(PREF_BOOL_DEFAULTS.get(PrefBoolKey.SHOW_FILE_NAMES)).assertEqual(true);
      expect(PREF_BOOL_DEFAULTS.get(PrefBoolKey.BOLD_TITLE)).assertEqual(true);
      expect(PREF_BOOL_DEFAULTS.get(PrefBoolKey.CENTERED_TITLE)).assertEqual(false);
      expect(PREF_BOOL_DEFAULTS.get(PrefBoolKey.CONTENT_BASED_COLOR)).assertEqual(true);
      expect(PREF_BOOL_DEFAULTS.get(PrefBoolKey.DEFAULT_PROGRESS_BAR)).assertEqual(false);
      expect(PREF_BOOL_DEFAULTS.get(PrefBoolKey.AUDIO_QUALITY_INFO)).assertEqual(false);
      expect(PREF_BOOL_DEFAULTS.get(PrefBoolKey.COOKIE_COVER)).assertEqual(false);
      expect(PREF_BOOL_DEFAULTS.get(PrefBoolKey.LYRIC_BOLD)).assertEqual(false);
      expect(PREF_BOOL_DEFAULTS.get(PrefBoolKey.LYRIC_CENTER)).assertEqual(false);
      expect(PREF_BOOL_DEFAULTS.get(PrefBoolKey.STATUS_BAR_LYRICS)).assertEqual(false);
      expect(PREF_BOOL_DEFAULTS.get(PrefBoolKey.TRIM_LYRICS)).assertEqual(true);
      expect(PREF_BOOL_DEFAULTS.get(PrefBoolKey.LYRIC_NO_ANIMATION)).assertEqual(false);
      expect(PREF_BOOL_DEFAULTS.get(PrefBoolKey.TRANSLATION_AUTO_WORD)).assertEqual(false);
      expect(PREF_BOOL_DEFAULTS.get(PrefBoolKey.LYRIC_UI_V2)).assertEqual(true);
      expect(PREF_BOOL_DEFAULTS.get(PrefBoolKey.AUTOPLAY)).assertEqual(false);
      expect(PREF_BOOL_DEFAULTS.get(PrefBoolKey.STOP_WHEN_DISMISS_TASK)).assertEqual(false);
      expect(PREF_BOOL_DEFAULTS.get(PrefBoolKey.ALBUM_COVERS)).assertEqual(true);
      expect(PREF_BOOL_DEFAULTS.get(PrefBoolKey.RG_DRC)).assertEqual(true);
      expect(PREF_BOOL_DEFAULTS.get(PrefBoolKey.COLOR_ACCURACY)).assertEqual(false);
      expect(PREF_BOOL_DEFAULTS.get(PrefBoolKey.MQ_PREVIEW)).assertEqual(false);
      expect(PREF_BOOL_DEFAULTS.size).assertEqual(23);
    });

    it('intDefaultsMatchAppendixA', 0, () => {
      expect(PREF_INT_DEFAULTS.get(PrefIntKey.ALBUM_ROUND_CORNER)).assertEqual(14);
      expect(PREF_INT_DEFAULTS.get(PrefIntKey.LYRIC_TEXT_SIZE)).assertEqual(34);
      expect(PREF_INT_DEFAULTS.get(PrefIntKey.MEDIASTORE_FILTER)).assertEqual(5);
      expect(PREF_INT_DEFAULTS.get(PrefIntKey.RG_RG_GAIN)).assertEqual(19);
      expect(PREF_INT_DEFAULTS.get(PrefIntKey.RG_NO_RG_GAIN)).assertEqual(0);
      expect(PREF_INT_DEFAULTS.get(PrefIntKey.RG_BOOST_GAIN)).assertEqual(0);
      expect(PREF_INT_DEFAULTS.size).assertEqual(6);
    });

    it('strDefaultsMatchAppendixA', 0, () => {
      expect(PREF_STR_DEFAULTS.get(PrefStrKey.THEME_MODE)).assertEqual('0');
      expect(PREF_STR_DEFAULTS.get(PrefStrKey.TABS)).assertEqual('');
      expect(PREF_STR_DEFAULTS.get(PrefStrKey.RG_MODE)).assertEqual('0');
      expect(PREF_STR_DEFAULTS.get(PrefStrKey.REPEAT_MODE)).assertEqual('0');
      expect(PREF_STR_DEFAULTS.size).assertEqual(4);
    });

    it('strSetDefaultsMatchAppendixA', 0, () => {
      const filter: string[] = PREF_STRSET_DEFAULTS.get(PrefStrSetKey.FOLDER_FILTER) ?? [];
      expect(filter.includes('Ringtones')).assertTrue();
      expect(filter.includes('Notifications')).assertTrue();
      expect(filter.includes('Alarms')).assertTrue();
      expect(filter.includes('Podcasts')).assertTrue();
      expect(filter.includes('Android/media')).assertTrue();
      expect(filter.includes('Audiobooks')).assertTrue();
      expect(filter.includes('Recordings')).assertTrue();
      expect(filter.length).assertEqual(7);
      const allow: string[] = PREF_STRSET_DEFAULTS.get(PrefStrSetKey.FOLDER_ALLOW) ?? [];
      expect(allow.length).assertEqual(0);
    });

    it('gettersFallBackToDefaultsWhenUninitialized', 0, () => {
      expect(PreferencesManager.getBoolean(PrefBoolKey.ALBUM_COVERS)).assertEqual(true);
      expect(PreferencesManager.getBoolean(PrefBoolKey.PURE_DARK)).assertEqual(false);
      expect(PreferencesManager.getInt(PrefIntKey.MEDIASTORE_FILTER)).assertEqual(5);
      expect(PreferencesManager.getInt(PrefIntKey.ALBUM_ROUND_CORNER)).assertEqual(14);
      expect(PreferencesManager.getString(PrefStrKey.THEME_MODE)).assertEqual('0');
      expect(PreferencesManager.getStringSet(PrefStrSetKey.FOLDER_ALLOW).length).assertEqual(0);
      expect(PreferencesManager.getStringSet(PrefStrSetKey.FOLDER_FILTER).length).assertEqual(7);
    });
  });
}
