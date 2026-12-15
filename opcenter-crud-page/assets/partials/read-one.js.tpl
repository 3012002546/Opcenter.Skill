        function readOne(key) {
            var filter;
            if (key.Id && /^[a-f0-9]{8}-(?:[a-f0-9]{4}-){3}[a-f0-9]{12}$/i.test(key.Id)) {
                filter = 'Id eq ' + key.Id;
@@KEY_LOOKUP@@
            } else {
                return $q.reject(new Error(text('ReadError')));
            }

            return dataService.getAll('$filter=' + filter + '&$top=2').then(function (result) {
                var rows = result && result.value;
                if (!result || result.succeeded === false || !Array.isArray(rows) || rows.length !== 1 ||
                    !rows[0] || !rows[0].Id || !(@@KEY_MATCH@@)) {
                    throw new Error(text('ReadError'));
                }
                return rows[0];
            });
        }
