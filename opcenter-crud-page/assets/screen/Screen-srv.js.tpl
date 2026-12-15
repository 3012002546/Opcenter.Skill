(function () {
    'use strict';
    angular.module('@@MODULE@@')
        .constant('@@SERVICEBASE@@.constants', ScreenServiceConstants())
        .service('@@SERVICE@@', ScreenService)
        .run(ScreenServiceRun);

    function ScreenServiceConstants() {
        return {
            data: {
                appName: '@@APP@@',
                entityName: '@@ENTITY@@',
                createPublicName: '@@CREATE@@',
                updatePublicName: '@@UPDATE@@',
                deletePublicName: '@@DELETE@@'
            }
        };
    }

    ScreenService.$inject = ['common.base', '@@SERVICEBASE@@.constants'];
    function ScreenService(base, context) {
        var self = this, backendService, config = context.data;
        activate();

        function activate() {
            backendService = base.services.runtime.backendService;
            exposeApi();
        }

        function exposeApi() {
            self.getAll = getAll;
            self.create = createEntity;
            self.update = updateEntity;
            self.delete = deleteEntity;
        }

        function getAll(options) {
            return backendService.findAll({
                appName: config.appName,
                entityName: config.entityName,
                options: options
            });
        }

        function createEntity(params) {
            return execCommand(config.createPublicName, params);
        }

        function updateEntity(params) {
            return execCommand(config.updatePublicName, params);
        }

        function deleteEntity(params) {
            return execCommand(config.deletePublicName, params);
        }

        function execCommand(publicName, params) {
            return backendService.invoke({
                appName: config.appName,
                commandName: publicName,
                params: params
            });
        }
    }

    ScreenServiceRun.$inject = ['@@SERVICEBASE@@.constants'];
    function ScreenServiceRun(context) {
        if (!context.data.entityName || !context.data.appName) { throw new Error('@@SERVICEBASE@@'); }
    }
}());
