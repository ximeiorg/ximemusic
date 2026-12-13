import { describe, expect, it } from '@ohos/hypium';
import { SortType } from '../main/ets/model/Sorter';
import { LayoutType, resolveSortType, resolveLayoutType, sortTypeFromName,
  sortTypeNameOf, layoutTypeFromName, layoutNameOf, sortKeyOf, layoutKeyOf } from
  '../main/ets/data/ListPrefs';

export default function listPrefsTest() {
  describe('ListPrefs', () => {
    it('name_roundtrip', 0, () => {
      expect(sortTypeFromName(sortTypeNameOf(SortType.ByTitleAscending)))
        .assertEqual(SortType.ByTitleAscending);
      expect(layoutTypeFromName(layoutNameOf(LayoutType.Grid)))
        .assertEqual(LayoutType.Grid);
      expect(sortTypeFromName('NoSuchType') === null).assertTrue();
      expect(layoutTypeFromName('') === null).assertTrue();
    });

    it('resolve_sort_invalid_or_unsupported_falls_back', 0, () => {
      const supported: SortType[] = [SortType.ByTitleAscending, SortType.ByTitleDescending];
      expect(resolveSortType('NoSuchType', supported, SortType.None)).assertEqual(SortType.None);
      expect(resolveSortType('BySizeAscending', supported, SortType.None))
        .assertEqual(SortType.None);
      expect(resolveSortType('ByTitleAscending', supported, SortType.None))
        .assertEqual(SortType.ByTitleAscending);
      // None 存储值也回退 initial
      expect(resolveSortType('None', supported, SortType.ByTitleDescending))
        .assertEqual(SortType.ByTitleDescending);
    });

    it('resolve_layout_none_falls_back', 0, () => {
      expect(resolveLayoutType('None', LayoutType.List)).assertEqual(LayoutType.List);
      expect(resolveLayoutType('CompactGrid', LayoutType.List)).assertEqual(LayoutType.CompactGrid);
    });

    it('keys_prefixed', 0, () => {
      expect(sortKeyOf('Songs')).assertEqual('SSongs');
      expect(layoutKeyOf('Albums')).assertEqual('LAlbums');
    });
  });
}
