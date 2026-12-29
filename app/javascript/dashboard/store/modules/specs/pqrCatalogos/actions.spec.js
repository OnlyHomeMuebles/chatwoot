import axios from 'axios';
import { actions } from '../../pqrCatalogos';
import types from '../../../mutation-types';

const commit = vi.fn();
const dispatch = vi.fn();
global.axios = axios;
vi.mock('axios');

describe('#actions', () => {
  beforeEach(() => {
    commit.mockClear();
    dispatch.mockClear();
  });

  describe('#fetchCatalogo', () => {
    it('guarda el catalogo por tipo', async () => {
      const registros = [
        { id: 1, codigo: 'garantia_producto', nombre: 'Garantía' },
      ];
      axios.get.mockResolvedValue({ data: registros });

      await actions.fetchCatalogo({ commit }, 'motivos_pqr');

      expect(commit.mock.calls).toEqual([
        [types.SET_PQR_ADMIN_UI_FLAG, { isFetching: true }],
        [types.SET_PQR_CATALOGO, { tipo: 'motivos_pqr', registros }],
        [types.SET_PQR_ADMIN_UI_FLAG, { isFetching: false }],
      ]);
    });
  });

  describe('#createCatalogo', () => {
    it('crea y recarga el catalogo afectado', async () => {
      axios.post.mockResolvedValue({ data: { id: 2 } });

      await actions.createCatalogo(
        { commit, dispatch },
        { tipo: 'resultados', data: { nombre: 'Procede', codigo: 'procede' } }
      );

      expect(dispatch).toHaveBeenCalledWith('fetchCatalogo', 'resultados');
      expect(commit.mock.calls).toEqual([
        [types.SET_PQR_ADMIN_UI_FLAG, { isSaving: true }],
        [types.SET_PQR_ADMIN_UI_FLAG, { isSaving: false }],
      ]);
    });
  });

  describe('#updateParametros', () => {
    it('guarda cada uno, recarga una sola vez y devuelve los rechazados', async () => {
      const error = new Error('422');
      axios.patch
        .mockResolvedValueOnce({ data: { id: 5 } })
        .mockRejectedValueOnce(error)
        .mockResolvedValueOnce({ data: { id: 7 } });

      const rechazados = await actions.updateParametros({ commit, dispatch }, [
        { id: 5, valor: '15' },
        { id: 6, valor: 'x' },
        { id: 7, valor: 'true' },
      ]);

      expect(axios.patch.mock.calls.map(([, cuerpo]) => cuerpo)).toEqual([
        { parametro: { valor: '15' } },
        { parametro: { valor: 'x' } },
        { parametro: { valor: 'true' } },
      ]);
      expect(dispatch.mock.calls).toEqual([['fetchParametros']]);
      expect(rechazados).toEqual([{ id: 6, error }]);
      expect(commit).toHaveBeenLastCalledWith(types.SET_PQR_ADMIN_UI_FLAG, {
        isSaving: false,
      });
    });
  });
});
