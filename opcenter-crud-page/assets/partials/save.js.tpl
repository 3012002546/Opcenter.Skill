        function save() {
            if (!self.ready || self.busy || self.pending || !self.validInputs) { return; }
            var params;
            self.error = '';
            try {
                params = buildParams();
            } catch (error) {
                self.error = error.message || text('Invalid');
                return;
            }

            self.busy = true;
            var request = @@WRITE_COMMAND@@;
            request.then(onSaveResult, onSaveResult);

            function onSaveResult(result) {
                var data = result && result.data;
                if (data && data.Succeeded === false && data.Error) {
                    self.busy = false;
                    self.error = data.Error.ErrorMessage || text('Invalid');
                    return;
                }
                if (!data || data.Succeeded !== true || !data.Id@@ID_MISMATCH@@) {
                    self.busy = false;
                    self.pending = { unknown: true, key: { @@RETRY_KEY@@ } };
                    self.error = text('Unknown');
                    return;
                }
                self.pending = { key: { Id: data.Id }, params: params };
                readBack();
            }
        }

        function retry() {
            if (self.pending && !self.busy) {
                self.busy = true;
                self.error = '';
                readBack();
            }
        }

        function readBack() {
            var receipt = self.pending;
            readOne(receipt.key).then(function (row) {
                if (!receipt.unknown && !matchesWrite(row, receipt.params)) {
                    onReadError();
                    return;
                }
                self.busy = false;
                $scope.$root.$broadcast(moduleKey + '.changed');
                if ($scope.$$destroyed) { return; }
                if (receipt.unknown) {
                    notifications.warning(text('Check'));
                    $state.go('@@STATE@@.select', { id: row.Id, selectedItem: row });
                } else {
                    notifications.info(text('Success'));
                    cancel();
                }
            }, onReadError);

            function onReadError() {
                self.busy = false;
                self.error = text(receipt.unknown ? 'Unknown' : 'Pending');
            }
        }
