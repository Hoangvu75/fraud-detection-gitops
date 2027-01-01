{{/*
SageMaker cannot change a model in place, so another model file or another serving image needs
another name. Then the new endpoint starts next to the old one.
*/}}
{{- define "endpoint" -}}
{{- $commit := regexFind ":[0-9a-f]{7}" .Values.images.serving | trimPrefix ":" | required "images.serving needs a commit as its tag" -}}
{{- printf "fraud-%v-%s" .Values.model.version $commit -}}
{{- end }}
