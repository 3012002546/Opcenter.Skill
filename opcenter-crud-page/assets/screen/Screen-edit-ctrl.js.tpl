(function () {
    'use strict';
    angular.module('@@MODULE@@').config(EditScreenStateConfig);

    EditScreenController.$inject = ['@@SERVICE@@', '$state', '$stateParams', 'common.base', '$scope', '$translate', '$q', 'common.widgets.notificationTile.globalService'];
    function EditScreenController(dataService, $state, $stateParams, common, $scope, $translate, $q, notifications) {
        var self = this, sidePanelManager, moduleKey = '@@KEY@@';
        activate();

        function activate() {
            init();
            registerEvents();
            sidePanelManager.setTitle($translate.instant(moduleKey + (self.disable ? '.Delete' : '.Edit')));
            sidePanelManager.open('e');
        }

        function init() {
            sidePanelManager = common.services.sidePanel.service;
            self.cancel = cancel;
            self.disable = $stateParams.disable === true;
            self.validInputs = false;
            self.save = save;
            self.retry = retry;
            initOptions();
            self.busy = true;
            readOne({ Id: $stateParams.id }).then(function (row) {
                ensureWritable(row);
                self.original = row;
                self.currentItem = {
                    @@DRAFT_FIELDS@@
                };
                self.ready = true;
            }).catch(function (error) {
                self.error = error.message || text('ReadError');
            }).finally(function () { self.busy = false; });
        }

        function registerEvents() {
            $scope.$on('$destroy', function () { sidePanelManager.close(); });
            $scope.$on('sit-property-grid.validity-changed', function (event, params) {
                self.validInputs = params.validity;
            });
        }

        function cancel() {
            if (!self.busy) { $state.go('^'); }
        }

        function text(key) {
            return $translate.instant(moduleKey + '.' + key);
        }

@@READ_ONE@@

        function ensureWritable(row) {
            if (!row.Id || !row.@@VERSION@@ || isNaN(Date.parse(row.@@VERSION@@)) || row.IsFrozen ||
                typeof row.@@ENABLED@@ !== 'boolean' || (self.disable && !row.@@ENABLED@@)) {
                throw new Error(text('Stale'));
            }
        }

@@FORM@@

        function buildParams() {
            var item = self.currentItem, original = self.original;
            ensureWritable(original);
            var reason = textValue(item.@@REASON@@, true).trim();
            if (self.disable) {
                return {
                    Id: original.Id,
                    @@EXPECTED@@: '@@PREFIX@@' + original.@@VERSION@@,
                    @@REASON@@: reason
                };
            }
            return {
                Id: original.Id,
                @@EXPECTED@@: '@@PREFIX@@' + original.@@VERSION@@,
                @@PARAM_FIELDS@@
            };
        }

        function matchesWrite(row, params) {
            if (self.disable) { return row.@@ENABLED@@ === false; }
            return row.@@SEARCH@@ === params.@@SEARCH@@ && row.@@ENABLED@@ === params.@@ENABLED@@ &&
                row.@@VERSION@@ !== self.original.@@VERSION@@;
        }

@@SAVE@@
    }

    EditScreenStateConfig.$inject = ['$stateProvider'];
    function EditScreenStateConfig($stateProvider) {
        var screenStateName = '@@STATE@@';
        var moduleFolder = '@@FOLDER@@';
        var state = {
            name: screenStateName + '.edit',
            url: '/edit/:id',
            views: {
                'property-area-container@': {
                    templateUrl: moduleFolder + '/@@SCREEN@@-edit.html',
                    controller: EditScreenController,
                    controllerAs: 'vm'
                }
            },
            params: { selectedItem: null, disable: false },
            data: { title: '@@KEY@@.Edit' }
        };
        $stateProvider.state(state);
    }
}());
