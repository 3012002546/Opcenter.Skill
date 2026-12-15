(function () {
    'use strict';
    angular.module('@@MODULE@@', []).config(StateConfig);

    StateConfig.$inject = ['$stateProvider'];
    function StateConfig($stateProvider) {
        // Individual Screen controllers register their own routes.
    }
}());
