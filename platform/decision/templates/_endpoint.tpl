{{/*
SageMaker cannot change a model in place, so another model file or another serving image needs
another name. Then the new endpoint starts next to the old one.
*/}}
{{- define "endpoint" -}}
{{- $commit := regexFind ":[0-9a-f]{7}" .Values.images.serving | trimPrefix ":" | required "images.serving needs a commit as its tag" -}}
{{- printf "fraud-%v-%s" .version $commit -}}
{{- end }}

{{/*
On only while the trial version is not the one that answers customers. A version may be a number or a string.
*/}}
{{- define "shadow.on" -}}
{{- if and (kindIs "map" .Values.shadow) (hasKey .Values.shadow "version") (ne (toString .Values.shadow.version) (toString .Values.model.version)) -}}
true
{{- end -}}
{{- end }}
